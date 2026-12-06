import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/app/theme/app_colors.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/location_sharing_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/group_location_map.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

final class LocationSharingPage extends StatefulWidget {
  const LocationSharingPage({super.key, required this.groupId});

  final int groupId;

  @override
  State<LocationSharingPage> createState() => _LocationSharingPageState();
}

class _LocationSharingPageState extends State<LocationSharingPage>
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
      unawaited(context.read<LocationSharingCubit>().refreshLocations());
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    appBar: AppBar(
      backgroundColor: AppColors.cardBackground,
      surfaceTintColor: Colors.transparent,
      title: const Text('Chia sẻ vị trí nhóm'),
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: Divider(height: 1, thickness: 1, color: AppColors.line),
      ),
    ),
    body: BlocBuilder<LocationSharingCubit, LocationSharingState>(
      builder: (context, state) => switch (state.status) {
        LocationSharingStatus.initial || LocationSharingStatus.loading =>
          const Center(child: CircularProgressIndicator()),
        LocationSharingStatus.forbidden => const ErrorView(
          message:
              'Chỉ du khách là thành viên đang hoạt động của nhóm chuyến đi mới có thể sử dụng chia sẻ vị trí.',
        ),
        LocationSharingStatus.notFound => const ErrorView(
          message: 'Không tìm thấy nhóm chuyến đi này.',
        ),
        LocationSharingStatus.error => ErrorView(
          message: 'Không thể tải thiết lập chia sẻ vị trí.',
          retryLabel: 'Thử lại',
          onRetry: () =>
              context.read<LocationSharingCubit>().load(widget.groupId),
        ),
        LocationSharingStatus.ready => _Content(state: state),
      },
    ),
  );
}

final class _Content extends StatelessWidget {
  const _Content({required this.state});

  final LocationSharingState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LocationSharingCubit>();
    final activelySharing = state.enabled && state.permissionGranted;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Khi bạn bật chia sẻ, chỉ các du khách là thành viên đang hoạt động trong nhóm này, bao gồm trưởng nhóm, mới xem được vị trí chính xác của bạn. Vị trí chỉ được gửi khi ứng dụng đang mở và thiết bị đã cấp quyền vị trí.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: 16),
        Card(
          child: SwitchListTile.adaptive(
            key: const Key('share-location-switch'),
            title: const Text('Chia sẻ vị trí của tôi với nhóm'),
            subtitle: Text(
              activelySharing
                  ? 'Đang bật · Chia sẻ khi ứng dụng đang mở'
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
        const SizedBox(height: 12),
        Text(
          state.permissionGranted
              ? 'Quyền vị trí trên thiết bị: đã cấp'
              : 'Thiết bị chưa cấp quyền vị trí. Vị trí của bạn không được chia sẻ.',
        ),
        if (!state.permissionGranted) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => unawaited(cubit.openSettings()),
            icon: const Icon(Icons.settings_outlined),
            label: const Text('Mở cài đặt thiết bị'),
          ),
        ],
        if (state.message != null) ...[
          const SizedBox(height: 12),
          Text(state.message!, key: const Key('location-sharing-message')),
        ],
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                'Vị trí thành viên gần đây',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              key: const Key('refresh-group-locations'),
              onPressed: () => unawaited(cubit.refreshLocations()),
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Cập nhật'),
            ),
          ],
        ),
        if (state.membersUnavailable)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Chưa tải được tên thành viên. Vui lòng cập nhật lại danh sách.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        const SizedBox(height: 8),
        GroupLocationMap(
          locations: state.locations,
          memberNames: state.memberNames,
          height: 300,
        ),
        if (state.locations.isEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Vị trí cũ sẽ tự động hết hạn.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        if (state.locations.isNotEmpty) ...[
          const SizedBox(height: 12),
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
                  state.memberNames[location.userId] ?? 'Thành viên nhóm',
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
      ],
    );
  }
}

String _recordedTime(BuildContext context, DateTime value) {
  final local = value.toLocal();
  return '${local.day}/${local.month}/${local.year} · '
      '${TimeOfDay.fromDateTime(local).format(context)}';
}
