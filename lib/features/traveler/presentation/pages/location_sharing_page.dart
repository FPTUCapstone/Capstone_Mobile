import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/group_location.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/location_sharing_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/widgets/group_location_map.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';
import 'package:url_launcher/url_launcher.dart';

final class LocationSharingPage extends StatelessWidget {
  const LocationSharingPage({super.key, required this.groupId});

  final int groupId;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chia sẻ vị trí nhóm')),
    body: BlocBuilder<LocationSharingCubit, LocationSharingState>(
      builder: (context, state) => switch (state.status) {
        LocationSharingStatus.initial || LocationSharingStatus.loading =>
          const Center(child: CircularProgressIndicator()),
        LocationSharingStatus.forbidden => const ErrorView(
          message:
              'Chỉ thành viên Traveler đang hoạt động của nhóm chuyến đi mới có thể sử dụng chia sẻ vị trí.',
        ),
        LocationSharingStatus.notFound => const ErrorView(
          message: 'Không tìm thấy nhóm chuyến đi này.',
        ),
        LocationSharingStatus.error => ErrorView(
          message: 'Không thể tải thiết lập chia sẻ vị trí.',
          retryLabel: 'Thử lại',
          onRetry: () => context.read<LocationSharingCubit>().load(groupId),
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
          'Khi bạn bật chia sẻ, chỉ các thành viên Traveler đang hoạt động trong nhóm này, bao gồm trưởng nhóm, mới xem được vị trí chính xác của bạn. Vị trí chỉ được gửi khi ứng dụng đang mở và thiết bị đã cấp quyền vị trí.',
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
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(
                state.memberNames[location.userId] ?? 'Thành viên nhóm',
              ),
              subtitle: Text(
                'Cập nhật: ${_recordedTime(context, location.recordedAtUtc)}',
              ),
              trailing: IconButton(
                key: Key('open-member-map-${location.userId}'),
                icon: const Icon(Icons.open_in_new, size: 20),
                tooltip: 'Mở Google Maps',
                onPressed: () => unawaited(_openMap(context, location)),
              ),
            ),
        ],
        const SizedBox(height: 8),
        Text(
          'Tọa độ chỉ được gửi đến Google khi bạn nhấn nút mở Google Maps.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: () => Navigator.maybePop(context),
          child: const Text('Đóng'),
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

Future<void> _openMap(BuildContext context, GroupLocation location) async {
  // Constructing the link is local. Only this explicit tap launches Google Maps.
  final uri = Uri.https('www.google.com', '/maps/search/', {
    'api': '1',
    'query': '${location.latitude},${location.longitude}',
  });
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
  } catch (_) {
    // Show the same safe recovery message for missing apps and launch failures.
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    const SnackBar(content: Text('Không thể mở bản đồ. Vui lòng thử lại.')),
  );
}
