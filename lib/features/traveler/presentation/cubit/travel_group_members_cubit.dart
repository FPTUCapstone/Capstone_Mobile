import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_members.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rename_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/rename_travel_group_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_state.dart';
import 'package:trip_mate_mobile/features/traveler/resources/travel_group_vi.dart';
import 'package:uuid/uuid.dart';

/// Loads the privacy-safe, read-only UC19 group membership list.
final class TravelGroupMembersCubit extends Cubit<TravelGroupMembersState> {
  TravelGroupMembersCubit({
    required TravelGroupRepository repository,
    RenameTravelGroupUseCase? renameUseCase,
    Uuid? uuid,
  }) : _repository = repository,
       _renameUseCase =
           renameUseCase ??
           (repository is RenameTravelGroupRepository
               ? RenameTravelGroupUseCase(
                   repository as RenameTravelGroupRepository,
                 )
               : null),
       _uuid = uuid ?? const Uuid(),
       super(const TravelGroupMembersInitial());

  final TravelGroupRepository _repository;
  final RenameTravelGroupUseCase? _renameUseCase;
  final Uuid _uuid;
  int _loadVersion = 0;
  bool _removing = false;
  bool _renaming = false;
  ({int groupId, int memberUserId, String key})? _uncertainAttempt;

  Future<String?> renameGroup({
    required int groupId,
    required String name,
  }) async {
    if (_renaming ||
        _removing ||
        isClosed ||
        state is! TravelGroupMembersSuccess) {
      return 'Hiện chưa thể đổi tên nhóm.';
    }
    final current = (state as TravelGroupMembersSuccess).members;
    if (current.groupId != groupId) {
      return 'Nhóm du lịch này không còn hoạt động.';
    }
    final useCase = _renameUseCase;
    if (useCase == null) {
      return 'Hiện chưa thể đổi tên nhóm.';
    }
    _renaming = true;
    try {
      final result = await useCase(groupId: groupId, name: name);
      if (isClosed) return null;
      final updated = TravelGroupMembers(
        groupId: current.groupId,
        groupName: result.name,
        itineraryId: current.itineraryId,
        members: current.members,
      );
      emit(
        TravelGroupMembersSuccess(
          updated,
          renamedNotice: 'Đã đổi tên nhóm thành "${result.name}".',
        ),
      );
      return null;
    } on AuthenticationFailure {
      if (!isClosed) emit(const TravelGroupMembersAuthenticationRequired());
      return 'Vui lòng đăng nhập để tiếp tục.';
    } on PermissionFailure {
      if (!isClosed) emit(const TravelGroupMembersPermissionDenied());
      return 'Chỉ trưởng nhóm đang hoạt động mới được đổi tên nhóm.';
    } on NotFoundFailure {
      if (!isClosed) emit(const TravelGroupMembersNotFound());
      return 'Không tìm thấy nhóm du lịch này.';
    } on ValidationFailure catch (failure) {
      return failure.message;
    } on ConflictFailure {
      return 'Nhóm đã đóng hoặc đã thay đổi. Vui lòng tải lại rồi thử lại.';
    } on NetworkFailure {
      return 'Mất kết nối. Vui lòng thử lại.';
    } on Failure {
      return 'Không thể đổi tên nhóm. Vui lòng thử lại.';
    } catch (_) {
      return 'Không thể đổi tên nhóm. Vui lòng thử lại.';
    } finally {
      _renaming = false;
    }
  }

  Future<void> removeMember({
    required int groupId,
    required int memberUserId,
  }) async {
    if (_removing || isClosed || state is! TravelGroupMembersSuccess) return;
    final members = (state as TravelGroupMembersSuccess).members;
    if (members.groupId != groupId ||
        !members.members.any(
          (member) => member.memberId == memberUserId && !member.isHost,
        )) {
      return;
    }
    _uncertainAttempt = (
      groupId: groupId,
      memberUserId: memberUserId,
      key: _uuid.v4(),
    );
    await _sendRemoval(members);
  }

  Future<void> retryRemoval() async {
    if (_removing ||
        isClosed ||
        state is! TravelGroupMembersRemovalRetryable ||
        _uncertainAttempt == null) {
      return;
    }
    await _sendRemoval((state as TravelGroupMembersRemovalRetryable).members);
  }

  Future<void> _sendRemoval(TravelGroupMembers members) async {
    final attempt = _uncertainAttempt;
    if (attempt == null) return;
    _removing = true;
    emit(TravelGroupMembersRemoving(members));
    try {
      final result = await _repository.removeGroupMember(
        groupId: attempt.groupId,
        memberUserId: attempt.memberUserId,
        idempotencyKey: attempt.key,
      );
      if (isClosed) return;
      if (result.groupId != attempt.groupId ||
          result.memberUserId != attempt.memberUserId) {
        _uncertainAttempt = null;
        emit(const TravelGroupMembersFailure());
        return;
      }
      // The response can be a replay of a past removal after the user rejoined.
      final current = await _repository.getTravelGroupMembers(
        groupId: attempt.groupId,
      );
      if (isClosed) return;
      _uncertainAttempt = null;
      if (current.members.any(
        (member) => member.memberId == attempt.memberUserId,
      )) {
        emit(
          TravelGroupMembersRemovalIssue(
            current,
            TravelGroupStringsVi.membershipChanged,
          ),
        );
      } else {
        emit(
          TravelGroupMembersSuccess(
            current,
            removedMemberName: result.memberName,
          ),
        );
      }
    } on AuthenticationFailure {
      if (!isClosed) emit(const TravelGroupMembersAuthenticationRequired());
      _uncertainAttempt = null;
    } on PermissionFailure {
      if (!isClosed) emit(const TravelGroupMembersPermissionDenied());
      _uncertainAttempt = null;
    } on NotFoundFailure {
      if (!isClosed) emit(const TravelGroupMembersNotFound());
      _uncertainAttempt = null;
    } on ConflictFailure {
      _uncertainAttempt = null;
      if (!isClosed) await load(groupId: attempt.groupId);
    } on ValidationFailure {
      _uncertainAttempt = null;
      if (!isClosed) {
        emit(
          TravelGroupMembersRemovalIssue(
            members,
            TravelGroupStringsVi.removalValidationIssue,
          ),
        );
      }
    } on Failure {
      if (!isClosed) emit(TravelGroupMembersRemovalRetryable(members));
    } catch (_) {
      if (!isClosed) emit(TravelGroupMembersRemovalRetryable(members));
    } finally {
      _removing = false;
    }
  }

  Future<void> load({required int groupId}) async {
    if (isClosed) return;
    final version = ++_loadVersion;
    emit(const TravelGroupMembersLoading());
    try {
      final members = await _repository.getTravelGroupMembers(groupId: groupId);
      if (isClosed || version != _loadVersion) return;
      emit(TravelGroupMembersSuccess(members));
    } on AuthenticationFailure {
      if (isClosed || version != _loadVersion) return;
      emit(const TravelGroupMembersAuthenticationRequired());
    } on PermissionFailure {
      if (isClosed || version != _loadVersion) return;
      emit(const TravelGroupMembersPermissionDenied());
    } on NotFoundFailure {
      if (isClosed || version != _loadVersion) return;
      emit(const TravelGroupMembersNotFound());
    } on Failure {
      if (isClosed || version != _loadVersion) return;
      emit(const TravelGroupMembersFailure());
    } catch (_) {
      if (isClosed || version != _loadVersion) return;
      emit(const TravelGroupMembersFailure());
    }
  }
}
