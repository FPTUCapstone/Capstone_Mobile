import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/chat.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/conversation_location_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/group_location_map.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

/// Generalized live location map scoped strictly to one [ChatThreadRef]
/// (`group`, `chatGroup`, or `direct`).
final class ConversationLocationPage extends StatefulWidget {
  const ConversationLocationPage({
    super.key,
    required this.conversation,
    this.title,
  });

  final ChatThreadRef conversation;
  final String? title;

  @override
  State<ConversationLocationPage> createState() =>
      _ConversationLocationPageState();
}

class _ConversationLocationPageState extends State<ConversationLocationPage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(context.read<ConversationLocationCubit>().refreshLocations());
    }
  }

  @override
  Widget build(BuildContext context) {
    final pageTitle = widget.title?.trim().isNotEmpty == true
        ? 'Vị trí trực tiếp · ${widget.title!.trim()}'
        : 'Chia sẻ vị trí trực tiếp';

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.cardBackground,
        surfaceTintColor: Colors.transparent,
        title: Text(pageTitle),
        bottom: const PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: AppColors.line),
        ),
      ),
      body: BlocBuilder<ConversationLocationCubit, ConversationLocationState>(
        builder: (context, state) => switch (state.status) {
          ConversationLocationStatus.initial ||
          ConversationLocationStatus.loading => const Center(
            child: CircularProgressIndicator(),
          ),
          ConversationLocationStatus.forbidden => const ErrorView(
            message:
                'Chỉ thành viên đang hoạt động trong cuộc trò chuyện này mới có thể sử dụng chia sẻ vị trí.',
          ),
          ConversationLocationStatus.notFound => const ErrorView(
            message: 'Không tìm thấy cuộc trò chuyện này.',
          ),
          ConversationLocationStatus.error => ErrorView(
            message: 'Không thể tải vị trí trực tiếp.',
            retryLabel: 'Thử lại',
            onRetry: () => context.read<ConversationLocationCubit>().load(
              widget.conversation,
            ),
          ),
          ConversationLocationStatus.ready => _Body(state: state),
        },
      ),
    );
  }
}

final class _Body extends StatelessWidget {
  const _Body({required this.state});

  final ConversationLocationState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ConversationLocationCubit>();
    final activelySharing = state.enabled && state.permissionGranted;
    final groupLocations = state.locations
        .map(
          (item) => GroupLocation(
            userId: item.userId,
            latitude: item.latitude,
            longitude: item.longitude,
            recordedAtUtc: item.recordedAtUtc,
          ),
        )
        .toList(growable: false);
    final names = <int, String>{
      for (final item in state.locations) item.userId: item.displayName,
    };

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: GroupLocationMap(
            locations: groupLocations,
            memberNames: names,
            height: 280,
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: SwitchListTile.adaptive(
                  key: const Key('conversation-share-location-switch'),
                  title: const Text('Chia sẻ vị trí trực tiếp của tôi'),
                  subtitle: Text(
                    activelySharing
                        ? 'Đang bật · Cập nhật khi ứng dụng đang mở'
                        : state.enabled
                        ? 'Tạm dừng · Chưa được cấp quyền vị trí'
                        : 'Đang tắt',
                  ),
                  value: state.enabled,
                  onChanged: state.saving
                      ? null
                      : (value) => unawaited(cubit.setEnabled(value)),
                ),
              ),
              if (state.saving) const LinearProgressIndicator(),
              if (!state.permissionGranted) ...[
                const SizedBox(height: 8),
                Text(
                  'Thiết bị chưa cấp quyền vị trí. Vị trí của bạn không được chia sẻ.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => unawaited(cubit.openSettings()),
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('Mở cài đặt thiết bị'),
                ),
              ],
              if (state.message != null) ...[
                const SizedBox(height: 10),
                Text(
                  state.message!,
                  key: const Key('conversation-location-message'),
                ),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Đang chia sẻ trong cuộc trò chuyện',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  TextButton.icon(
                    key: const Key('refresh-conversation-locations'),
                    onPressed: () => unawaited(cubit.refreshLocations()),
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Cập nhật'),
                  ),
                ],
              ),
              if (state.locations.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Hiện chưa có ai chia sẻ vị trí. Vị trí cũ sẽ tự động hết hạn.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              for (final location in state.locations)
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  decoration: BoxDecoration(
                    color: AppColors.cardBackground,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.primarySoft,
                      child: Icon(
                        Icons.location_on_outlined,
                        color: AppColors.primary,
                      ),
                    ),
                    title: Text(
                      location.displayName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: AppColors.ink,
                      ),
                    ),
                    subtitle: Text(
                      'Cập nhật: ${_recordedTime(context, location.recordedAtUtc)}',
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

String _recordedTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  return '${local.day}/${local.month}/${local.year} · '
      '${TimeOfDay.fromDateTime(local).format(context)}';
}
