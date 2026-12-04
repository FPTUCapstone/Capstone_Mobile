import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/location_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/location_share_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/group_location_publisher.dart';

const _unchanged = Object();

enum ConversationLocationStatus {
  initial,
  loading,
  ready,
  forbidden,
  notFound,
  error,
}

final class ConversationLocationState extends Equatable {
  const ConversationLocationState({
    this.status = ConversationLocationStatus.initial,
    this.enabled = false,
    this.permissionGranted = false,
    this.saving = false,
    this.locations = const [],
    this.message,
    this.updatedAtUtc,
  });

  final ConversationLocationStatus status;
  final bool enabled;
  final bool permissionGranted;
  final bool saving;
  final List<ConversationLocation> locations;
  final String? message;
  final DateTime? updatedAtUtc;

  ConversationLocationState copyWith({
    ConversationLocationStatus? status,
    bool? enabled,
    bool? permissionGranted,
    bool? saving,
    List<ConversationLocation>? locations,
    Object? message = _unchanged,
    Object? updatedAtUtc = _unchanged,
  }) => ConversationLocationState(
    status: status ?? this.status,
    enabled: enabled ?? this.enabled,
    permissionGranted: permissionGranted ?? this.permissionGranted,
    saving: saving ?? this.saving,
    locations: locations ?? this.locations,
    message: identical(message, _unchanged) ? this.message : message as String?,
    updatedAtUtc: identical(updatedAtUtc, _unchanged)
        ? this.updatedAtUtc
        : updatedAtUtc as DateTime?,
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
  ];
}

final class ConversationLocationCubit extends Cubit<ConversationLocationState> {
  ConversationLocationCubit({
    required LocationShareRepository repository,
    required GroupLocationPublisher publisher,
  }) : _repository = repository,
       _publisher = publisher,
       super(const ConversationLocationState());

  final LocationShareRepository _repository;
  final GroupLocationPublisher _publisher;
  Timer? _refreshTimer;
  ChatThreadRef? _conversation;
  int _version = 0;

  Future<void> load(ChatThreadRef conversation) async {
    final version = ++_version;
    _conversation = conversation;
    _refreshTimer?.cancel();
    emit(
      const ConversationLocationState(
        status: ConversationLocationStatus.loading,
      ),
    );
    try {
      final setting = await _repository.getSetting(conversation);
      if (isClosed || version != _version) return;
      final permission = await _publisher.ensurePermission();
      if (isClosed || version != _version) return;
      if (setting.enabled && permission) {
        await _publisher.startConversation(conversation);
      } else if (setting.enabled) {
        try {
          await _repository.clear(conversation);
        } catch (_) {}
      }
      final locations = await _repository.getLocations(conversation);
      if (isClosed || version != _version) return;
      emit(
        ConversationLocationState(
          status: ConversationLocationStatus.ready,
          enabled: setting.enabled,
          permissionGranted: permission,
          updatedAtUtc: setting.updatedAtUtc,
          locations: locations,
        ),
      );
      _refreshTimer = Timer.periodic(
        const Duration(seconds: 15),
        (_) => unawaited(refreshLocations()),
      );
    } on PermissionFailure {
      if (!isClosed && version == _version) {
        emit(
          const ConversationLocationState(
            status: ConversationLocationStatus.forbidden,
          ),
        );
      }
    } on NotFoundFailure {
      if (!isClosed && version == _version) {
        emit(
          const ConversationLocationState(
            status: ConversationLocationStatus.notFound,
          ),
        );
      }
    } catch (_) {
      if (!isClosed && version == _version) {
        emit(
          const ConversationLocationState(
            status: ConversationLocationStatus.error,
          ),
        );
      }
    }
  }

  Future<void> setEnabled(bool enabled) async {
    final conversation = _conversation;
    if (isClosed ||
        conversation == null ||
        state.status != ConversationLocationStatus.ready ||
        state.saving) {
      return;
    }
    if (enabled == state.enabled) return;
    final version = _version;
    emit(state.copyWith(saving: true, message: null));
    try {
      if (enabled && !await _publisher.ensurePermission(request: true)) {
        if (!isClosed && version == _version) {
          emit(
            state.copyWith(
              saving: false,
              permissionGranted: false,
              message: 'Cần cấp quyền vị trí trước khi chia sẻ.',
            ),
          );
        }
        return;
      }

      final setting = await _repository.updateSetting(conversation, enabled);
      if (isClosed || version != _version) return;
      if (enabled) {
        try {
          await _publisher.startConversation(conversation);
          if (isClosed || version != _version) {
            await _publisher.stopConversation(conversation);
            return;
          }
        } catch (_) {
          try {
            await _repository.clear(conversation);
          } catch (_) {}
          if (!isClosed && version == _version) {
            emit(
              state.copyWith(
                enabled: true,
                permissionGranted: false,
                updatedAtUtc: setting.updatedAtUtc,
                saving: false,
                message:
                    'Đã lưu lựa chọn nhưng GPS chưa khả dụng. Chia sẻ vị trí đang tạm dừng.',
              ),
            );
          }
          return;
        }
      } else {
        await _publisher.stopConversation(conversation);
        if (isClosed || version != _version) return;
      }
      if (isClosed || version != _version) return;
      emit(
        state.copyWith(
          enabled: setting.enabled,
          permissionGranted: enabled ? true : state.permissionGranted,
          updatedAtUtc: setting.updatedAtUtc,
          saving: false,
          message: enabled
              ? 'Đang chia sẻ vị trí trực tiếp khi ứng dụng mở.'
              : 'Đã dừng chia sẻ vị trí.',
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
    final conversation = _conversation;
    if (isClosed ||
        conversation == null ||
        state.status != ConversationLocationStatus.ready) {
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
        await _publisher.startConversation(conversation);
        if (isClosed || version != _version) {
          await _publisher.stopConversation(conversation);
          return;
        }
      }
      final locations = await _repository.getLocations(conversation);
      if (!isClosed && version == _version) {
        emit(
          state.copyWith(permissionGranted: permission, locations: locations),
        );
      }
    } on PermissionFailure {
      if (!isClosed && version == _version) {
        _refreshTimer?.cancel();
        emit(
          state.copyWith(
            status: ConversationLocationStatus.forbidden,
            locations: const [],
          ),
        );
      }
    } catch (_) {
      if (!isClosed && version == _version) {
        emit(
          state.copyWith(
            message: 'Không thể cập nhật vị trí trực tiếp. Vui lòng thử lại.',
          ),
        );
      }
    }
  }

  Future<void> openSettings() async {
    await _publisher.openSettings();
  }

  @override
  Future<void> close() async {
    ++_version;
    _refreshTimer?.cancel();
    await super.close();
  }
}
