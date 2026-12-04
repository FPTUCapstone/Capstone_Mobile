import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/group_location_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_group_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';

const _locationUnchanged = Object();

enum LocationSharingStatus {
  initial,
  loading,
  ready,
  forbidden,
  notFound,
  error,
}

final class LocationSharingState extends Equatable {
  const LocationSharingState({
    this.status = LocationSharingStatus.initial,
    this.enabled = false,
    this.permissionGranted = false,
    this.saving = false,
    this.locations = const [],
    this.message,
    this.updatedAtUtc,
    this.memberNames = const {},
    this.membersUnavailable = false,
  });

  final LocationSharingStatus status;
  final bool enabled;
  final bool permissionGranted;
  final bool saving;
  final List<GroupLocation> locations;
  final String? message;
  final DateTime? updatedAtUtc;
  final Map<int, String> memberNames;
  final bool membersUnavailable;

  LocationSharingState copyWith({
    LocationSharingStatus? status,
    bool? enabled,
    bool? permissionGranted,
    bool? saving,
    List<GroupLocation>? locations,
    Object? message = _locationUnchanged,
    DateTime? updatedAtUtc,
    Map<int, String>? memberNames,
    bool? membersUnavailable,
  }) => LocationSharingState(
    status: status ?? this.status,
    enabled: enabled ?? this.enabled,
    permissionGranted: permissionGranted ?? this.permissionGranted,
    saving: saving ?? this.saving,
    locations: locations ?? this.locations,
    message: identical(message, _locationUnchanged)
        ? this.message
        : message as String?,
    updatedAtUtc: updatedAtUtc ?? this.updatedAtUtc,
    memberNames: memberNames ?? this.memberNames,
    membersUnavailable: membersUnavailable ?? this.membersUnavailable,
  );

  @override
  List<Object?> get props => [
    status,
    enabled,
    permissionGranted,
    saving,
    locations,
    message,
    updatedAtUtc,
    memberNames,
    membersUnavailable,
  ];
}

final class LocationSharingCubit extends Cubit<LocationSharingState> {
  LocationSharingCubit({
    required GroupLocationRepository repository,
    required GroupLocationPublisher publisher,
    TravelGroupRepository? membersRepository,
  }) : _repository = repository,
       _publisher = publisher,
       _membersRepository = membersRepository,
       super(const LocationSharingState());

  final GroupLocationRepository _repository;
  final GroupLocationPublisher _publisher;
  final TravelGroupRepository? _membersRepository;
  Timer? _refreshTimer;
  int? _groupId;
  int _version = 0;

  Future<void> load(int groupId) async {
    final version = ++_version;
    _groupId = groupId;
    _refreshTimer?.cancel();
    emit(const LocationSharingState(status: LocationSharingStatus.loading));
    try {
      final setting = await _repository.getSetting(groupId);
      final directory = await _memberDirectory(groupId);
      if (isClosed || version != _version) return;
      final permission = await _publisher.ensurePermission();
      if (isClosed || version != _version) return;
      if (setting.enabled && permission) {
        await _publisher.start(groupId);
      } else if (setting.enabled) {
        try {
          await _repository.clear(groupId);
        } catch (_) {
          // A failed clear is bounded by the server's freshness window.
        }
      }
      final locations = await _repository.getLocations(groupId);
      if (isClosed || version != _version) return;
      emit(
        LocationSharingState(
          status: LocationSharingStatus.ready,
          enabled: setting.enabled,
          permissionGranted: permission,
          updatedAtUtc: setting.updatedAtUtc,
          locations: locations,
          memberNames: directory.names,
          membersUnavailable: directory.unavailable,
        ),
      );
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(refreshLocations()),
      );
    } on PermissionFailure {
      if (!isClosed && version == _version) {
        emit(
          const LocationSharingState(status: LocationSharingStatus.forbidden),
        );
      }
    } on NotFoundFailure {
      if (!isClosed && version == _version) {
        emit(
          const LocationSharingState(status: LocationSharingStatus.notFound),
        );
      }
    } catch (_) {
      if (!isClosed && version == _version) {
        emit(const LocationSharingState(status: LocationSharingStatus.error));
      }
    }
  }

  Future<void> setEnabled(bool enabled) async {
    final groupId = _groupId;
    if (isClosed ||
        groupId == null ||
        state.status != LocationSharingStatus.ready ||
        state.saving) {
      return;
    }
    if (enabled == state.enabled) return;
    final version = _version;
    emit(state.copyWith(saving: true));
    try {
      if (enabled && !await _publisher.ensurePermission(request: true)) {
        if (!isClosed && version == _version) {
          emit(
            state.copyWith(
              saving: false,
              permissionGranted: false,
              message: 'Cần cấp quyền vị trí trước khi chia sẻ với nhóm này.',
            ),
          );
        }
        return;
      }

      final setting = await _repository.updateSetting(groupId, enabled);
      if (isClosed || version != _version) return;
      if (enabled) {
        try {
          await _publisher.start(groupId);
          if (isClosed || version != _version) {
            await _publisher.stop(groupId);
            return;
          }
        } catch (_) {
          try {
            await _repository.clear(groupId);
          } catch (_) {
            // Server freshness limit also hides abandoned positions.
          }
          if (!isClosed && version == _version) {
            emit(
              state.copyWith(
                enabled: true,
                permissionGranted: false,
                updatedAtUtc: setting.updatedAtUtc,
                saving: false,
                locations: const [],
                message:
                    'Đã lưu lựa chọn nhưng GPS chưa khả dụng. Chia sẻ vị trí đang tạm dừng.',
              ),
            );
          }
          return;
        }
      } else {
        await _publisher.stop(groupId);
        if (isClosed || version != _version) return;
      }
      if (isClosed || version != _version) return;
      emit(
        state.copyWith(
          enabled: setting.enabled,
          permissionGranted: enabled ? true : state.permissionGranted,
          updatedAtUtc: setting.updatedAtUtc,
          saving: false,
          locations: enabled ? state.locations : const [],
          message: enabled
              ? 'Đã lưu lựa chọn. Vị trí chỉ được gửi khi ứng dụng đang mở và GPS khả dụng.'
              : 'Đã tắt chia sẻ vị trí.',
        ),
      );
      await refreshLocations();
    } catch (_) {
      if (!isClosed && version == _version) {
        emit(
          state.copyWith(
            saving: false,
            message: 'Không thể lưu lựa chọn chia sẻ vị trí. Vui lòng thử lại.',
          ),
        );
      }
    }
  }

  Future<void> refreshLocations() async {
    final groupId = _groupId;
    if (isClosed ||
        groupId == null ||
        state.status != LocationSharingStatus.ready) {
      return;
    }
    final version = _version;
    try {
      final permission = await _publisher.ensurePermission();
      if (isClosed || version != _version) return;
      if (!permission && state.enabled) {
        await _publisher.pauseForPermission();
        if (isClosed || version != _version) return;
      }
      if (permission && state.enabled && !state.permissionGranted) {
        await _publisher.start(groupId);
        if (isClosed || version != _version) {
          await _publisher.stop(groupId);
          return;
        }
      }
      final locations = await _repository.getLocations(groupId);
      final directory = await _memberDirectory(groupId);
      if (!isClosed && version == _version) {
        emit(
          state.copyWith(
            permissionGranted: permission,
            locations: locations,
            memberNames: directory.names,
            membersUnavailable: directory.unavailable,
          ),
        );
      }
    } on PermissionFailure {
      if (!isClosed && version == _version) {
        _refreshTimer?.cancel();
        emit(
          state.copyWith(
            status: LocationSharingStatus.forbidden,
            locations: const [],
          ),
        );
      }
    } catch (_) {
      if (!isClosed && version == _version) {
        emit(
          state.copyWith(
            message: 'Không thể cập nhật vị trí nhóm. Vui lòng thử lại.',
          ),
        );
      }
    }
  }

  Future<void> openSettings() async {
    await _publisher.openSettings();
  }

  Future<({Map<int, String> names, bool unavailable})> _memberDirectory(
    int groupId,
  ) async {
    final repository = _membersRepository;
    if (repository == null) return (names: <int, String>{}, unavailable: false);
    try {
      final group = await repository.getTravelGroupMembers(groupId: groupId);
      if (group.groupId != groupId || group.itineraryId <= 0) {
        throw const PermissionFailure();
      }
      return (
        names: Map<int, String>.unmodifiable({
          for (final member in group.members)
            if (member.displayName.trim().isNotEmpty)
              member.memberId: member.displayName.trim(),
        }),
        unavailable: false,
      );
    } on PermissionFailure {
      rethrow;
    } on AuthenticationFailure {
      rethrow;
    } on NotFoundFailure {
      rethrow;
    } catch (_) {
      // Positions remain usable when the member directory is temporarily offline.
      return (names: <int, String>{}, unavailable: true);
    }
  }

  @override
  Future<void> close() async {
    ++_version;
    _refreshTimer?.cancel();
    await super.close();
  }
}
