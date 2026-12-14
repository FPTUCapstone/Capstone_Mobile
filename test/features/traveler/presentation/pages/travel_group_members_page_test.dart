import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/constants/app_constants.dart';
import 'package:trip_mate_mobile/core/storage/secure_storage_service.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_invitation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_member_removal.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_member.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_group_members.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/rename_travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/rename_travel_group_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_group_members_state.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/travel_group_members_page.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/remove_group_member_dialog.dart';

void main() {
  testWidgets('renders host badge and fallback avatar for a long member name', (
    tester,
  ) async {
    final cubit = TravelGroupMembersCubit(repository: _NeverCalledRepository());
    cubit.emitForTest(
      TravelGroupMembersSuccess(
        TravelGroupMembers(
          groupId: 42,
          groupName: 'Da Nang Weekend',
          itineraryId: 10,
          members: [
            TravelGroupMember(
              memberId: 101,
              displayName:
                  'A very long traveler name that must remain readable',
              isHost: true,
              joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
              locationSharingEnabled: false,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const TravelGroupMembersPage(groupId: 42),
        ),
      ),
    );

    expect(find.text('Trưởng nhóm'), findsOneWidget);
    expect(find.text('Lịch trình'), findsOneWidget);
    expect(find.text('#10'), findsOneWidget);
    expect(find.text('RR'), findsOneWidget);
    expect(find.textContaining('A very long traveler name'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Host sees Remove button on non-host members and opens Remove dialog (UC-20 Screen #59)',
    (tester) async {
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              isHost: true,
              currentUserId: 101,
            ),
          ),
        ),
      );

      // Host should NOT see remove button for Alice Host (BR-45)
      expect(find.byKey(const Key('remove_member_button_101')), findsNothing);

      // Host should see remove button for Bob Member (BR-45)
      expect(find.byKey(const Key('remove_member_button_102')), findsOneWidget);

      // Tap remove button
      await tester.tap(find.byKey(const Key('remove_member_button_102')));
      await tester.pumpAndSettle();

      // Verify Screen #59 sheet opens with Vietnamese MSG59
      expect(find.byType(RemoveGroupMemberDialog), findsOneWidget);
      expect(
        find.text('Bạn có chắc muốn xóa Bob Member khỏi nhóm này không?'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Non-host viewer does not see Remove button for any member (BR-45)',
    (tester) async {
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              isHost: false,
              currentUserId: 102,
            ),
          ),
        ),
      );

      expect(find.text('Xóa'), findsNothing);
      expect(find.byKey(const Key('remove_member_button_101')), findsNothing);
      expect(find.byKey(const Key('remove_member_button_102')), findsNothing);
    },
  );

  testWidgets(
    'Stale or spoofed isHost flag is rejected when authoritative loaded data shows another Host',
    (tester) async {
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              isHost: true, // Spoofed or stale extra
              currentUserId: 102, // Bob is NOT the authoritative host
            ),
          ),
        ),
      );

      expect(find.text('Xóa'), findsNothing);
      expect(find.byKey(const Key('remove_member_button_101')), findsNothing);
      expect(find.byKey(const Key('remove_member_button_102')), findsNothing);
    },
  );

  testWidgets(
    'P2 Fail-Closed: When currentUserId is null, isHost route flag is rejected and Remove buttons are hidden',
    (tester) async {
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              isHost: true, // GoRouter extra or constructor flag says Host
              currentUserId: null, // But user identity is unavailable
            ),
          ),
        ),
      );

      expect(find.text('Xóa'), findsNothing);
      expect(find.byKey(const Key('remove_member_button_101')), findsNothing);
      expect(find.byKey(const Key('remove_member_button_102')), findsNothing);
    },
  );

  testWidgets(
    'P2 Authoritative Host: Viewer matching loaded host sees Remove button even if isHost is false or omitted',
    (tester) async {
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              isHost: false, // isHost flag is false
              currentUserId: 101, // But user identity matches loaded host!
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('remove_member_button_102')), findsOneWidget);
    },
  );

  testWidgets('P2 Fail-Closed: Group with no designated host fails closed', (
    tester,
  ) async {
    final cubit = TravelGroupMembersCubit(repository: _NeverCalledRepository());
    cubit.emitForTest(
      TravelGroupMembersSuccess(
        TravelGroupMembers(
          groupId: 42,
          groupName: 'Da Nang Weekend',
          itineraryId: 10,
          members: [
            TravelGroupMember(
              memberId: 101,
              displayName: 'Alice Member',
              isHost: false,
              joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
              locationSharingEnabled: false,
            ),
            TravelGroupMember(
              memberId: 102,
              displayName: 'Bob Member',
              isHost: false,
              joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
              locationSharingEnabled: false,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const TravelGroupMembersPage(
            groupId: 42,
            isHost: true,
            currentUserId: 101,
          ),
        ),
      ),
    );

    expect(find.text('Remove'), findsNothing);
  });

  testWidgets(
    'P2 Session Storage: Asynchronously resolves user ID from SecureStorageService JWT and reveals host controls',
    (tester) async {
      final storage = _FakeStorage();
      final header = _base64UrlEncodeJson({'alg': 'HS256', 'typ': 'JWT'});
      final payload = _base64UrlEncodeJson({'sub': '101'});
      await storage.write(AppConstants.accessTokenKey, '$header.$payload.sig');

      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
      );
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: TravelGroupMembersPage(groupId: 42, storage: storage),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.byKey(const Key('remove_member_button_102')), findsOneWidget);
    },
  );

  testWidgets('Opening Remove dialog from members page enables confirmation', (
    tester,
  ) async {
    final cubit = TravelGroupMembersCubit(repository: _NeverCalledRepository());
    cubit.emitForTest(
      TravelGroupMembersSuccess(
        TravelGroupMembers(
          groupId: 42,
          groupName: 'Da Nang Weekend',
          itineraryId: 10,
          members: [
            TravelGroupMember(
              memberId: 101,
              displayName: 'Alice Host',
              isHost: true,
              joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
              locationSharingEnabled: false,
            ),
            TravelGroupMember(
              memberId: 102,
              displayName: 'Bob Member',
              isHost: false,
              joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
              locationSharingEnabled: false,
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const TravelGroupMembersPage(
            groupId: 42,
            isHost: true,
            currentUserId: 101,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('remove_member_button_102')));
    await tester.pumpAndSettle();

    expect(find.byType(RemoveGroupMemberDialog), findsOneWidget);
    final confirmBtn = tester.widget<FilledButton>(
      find.byKey(const Key('remove_member_confirm_button')),
    );
    expect(confirmBtn.onPressed, isNotNull);
  });

  testWidgets('confirmed removal refreshes list before showing MSG60', (
    tester,
  ) async {
    final host = TravelGroupMember(
      memberId: 101,
      displayName: 'Alice Host',
      isHost: true,
      joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
      locationSharingEnabled: false,
    );
    final active = TravelGroupMembers(
      groupId: 42,
      groupName: 'Da Nang Weekend',
      itineraryId: 10,
      members: [
        host,
        TravelGroupMember(
          memberId: 102,
          displayName: 'Bob Member',
          isHost: false,
          joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
          locationSharingEnabled: false,
        ),
      ],
    );
    final repository = _SuccessfulRemovalRepository(
      TravelGroupMembers(
        groupId: 42,
        groupName: 'Da Nang Weekend',
        itineraryId: 10,
        members: [host],
      ),
    );
    final cubit = TravelGroupMembersCubit(repository: repository);
    addTearDown(cubit.close);
    cubit.emitForTest(TravelGroupMembersSuccess(active));

    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const TravelGroupMembersPage(groupId: 42, currentUserId: 101),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('remove_member_button_102')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remove_member_confirm_button')));
    await tester.pumpAndSettle();

    expect(repository.deleteCalls, 1);
    expect(find.text('Bob Member đã được xóa khỏi nhóm.'), findsOneWidget);
    expect(find.text('Bob Member'), findsNothing);
  });

  testWidgets(
    'Active Host can rename travel group with validation and no Dissolve button exists',
    (tester) async {
      final renameRepo = _FakeRenameRepository();
      final cubit = TravelGroupMembersCubit(
        repository: _NeverCalledRepository(),
        renameUseCase: RenameTravelGroupUseCase(renameRepo),
      );
      addTearDown(cubit.close);
      cubit.emitForTest(
        TravelGroupMembersSuccess(
          TravelGroupMembers(
            groupId: 42,
            groupName: 'Da Nang Weekend',
            itineraryId: 10,
            members: [
              TravelGroupMember(
                memberId: 101,
                displayName: 'Alice Host',
                isHost: true,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 9),
                locationSharingEnabled: false,
              ),
              TravelGroupMember(
                memberId: 102,
                displayName: 'Bob Member',
                isHost: false,
                joinedAtUtc: DateTime.utc(2026, 9, 21, 10),
                locationSharingEnabled: false,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const TravelGroupMembersPage(
              groupId: 42,
              currentUserId: 101,
            ),
          ),
        ),
      );

      expect(
        find.byKey(const Key('rename_travel_group_button')),
        findsOneWidget,
      );
      expect(find.textContaining('Dissolve'), findsNothing);
      expect(find.textContaining('Giải tán'), findsNothing);

      await tester.tap(find.byKey(const Key('rename_travel_group_button')));
      await tester.pumpAndSettle();
      // Audit 2026-12-02 bug #8: the dialog was English on the Vietnamese UC-20 screen.
      expect(find.text('Đổi tên nhóm'), findsOneWidget);
      expect(find.text('Lưu'), findsOneWidget);
      expect(find.text('Hủy'), findsOneWidget);
      expect(find.text('Rename travel group'), findsNothing);
      await tester.enterText(
        find.byKey(const Key('rename_travel_group_input')),
        '   ',
      );
      await tester.tap(find.byKey(const Key('rename_travel_group_save')));
      await tester.pumpAndSettle();
      expect(find.text('Tên nhóm cần có từ 1 đến 150 ký tự.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('rename_travel_group_input')),
        'Da Nang Autumn 2026',
      );
      await tester.tap(find.byKey(const Key('rename_travel_group_save')));
      await tester.pumpAndSettle();

      expect(renameRepo.lastName, 'Da Nang Autumn 2026');
      expect(find.text('Da Nang Autumn 2026'), findsOneWidget);
    },
  );
}

final class _FakeRenameRepository implements RenameTravelGroupRepository {
  String? lastName;

  @override
  Future<({int groupId, String name})> renameTravelGroup({
    required int groupId,
    required String name,
  }) async {
    lastName = name;
    return (groupId: groupId, name: name);
  }
}

String _base64UrlEncodeJson(Map<String, dynamic> data) =>
    base64Url.encode(utf8.encode(json.encode(data)));

final class _FakeStorage implements SecureStorageService {
  final Map<String, String> _data = {};

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async {
    _data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _data.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _data.clear();
  }
}

class _NeverCalledRepository implements TravelGroupRepository {
  @override
  Future<GroupMemberRemoval> removeGroupMember({
    required int groupId,
    required int memberUserId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<TravelGroupMembers> getTravelGroupMembers({required int groupId}) =>
      throw UnimplementedError();

  @override
  Future<TravelGroup> createTravelGroup({
    required String name,
    required int itineraryId,
    required String idempotencyKey,
    List<int> memberUserIds = const [],
  }) => throw UnimplementedError();

  @override
  Future<GroupInvitation> getOrCreateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<GroupInvitation> regenerateGroupInvitation({
    required int groupId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<TravelGroup> joinTravelGroup({
    required String invitationCode,
    required String idempotencyKey,
  }) => throw UnimplementedError();
}

final class _SuccessfulRemovalRepository extends _NeverCalledRepository {
  _SuccessfulRemovalRepository(this.refreshed);

  final TravelGroupMembers refreshed;
  int deleteCalls = 0;

  @override
  Future<GroupMemberRemoval> removeGroupMember({
    required int groupId,
    required int memberUserId,
    required String idempotencyKey,
  }) async {
    deleteCalls++;
    return GroupMemberRemoval(
      groupId: groupId,
      memberUserId: memberUserId,
      memberName: 'Bob Member',
      removedAtUtc: DateTime.utc(2026, 10, 27),
    );
  }

  @override
  Future<TravelGroupMembers> getTravelGroupMembers({
    required int groupId,
  }) async => refreshed;
}

extension on TravelGroupMembersCubit {
  void emitForTest(TravelGroupMembersState state) => emit(state);
}
