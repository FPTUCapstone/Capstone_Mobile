import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/messaging/domain/entities/itinerary_share.dart';
import 'package:trip_mate_mobile/features/messaging/domain/repositories/itinerary_share_repository.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/cubit/itinerary_share_cubit.dart';
import 'package:trip_mate_mobile/shared/widgets/error_view.dart';

class ItinerarySharePicker extends StatelessWidget {
  const ItinerarySharePicker({super.key, required this.cubit});
  final ItineraryShareCubit cubit;

  @override
  Widget build(
    BuildContext context,
  ) => BlocConsumer<ItineraryShareCubit, ItineraryShareState>(
    bloc: cubit,
    listenWhen: (previous, current) => !previous.sent && current.sent,
    listener: (context, state) => Navigator.pop(context, true),
    builder: (context, state) => PopScope(
      canPop: !state.sending,
      child: SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.85,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Chia sẻ lịch trình',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    onPressed: state.sending
                        ? null
                        : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Gửi bản sao chỉ đọc của lịch trình bạn sở hữu. '
                'Người nhận xem được bản đã chia sẻ.',
              ),
              TextButton.icon(
                key: const Key('refresh-share-itineraries'),
                onPressed: state.loading || state.sending
                    ? null
                    : cubit.refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Cập nhật danh sách'),
              ),
              if (state.loading) const LinearProgressIndicator(),
              if (state.error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    state.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (state.items.isEmpty && !state.loading && state.error == null)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('Chưa có lịch trình sở hữu nào để chia sẻ.'),
                ),
              for (final item in state.items)
                ListTile(
                  key: Key('share_itinerary_${item.itineraryId}'),
                  leading: Icon(
                    state.selectedId == item.itineraryId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                  ),
                  title: Text(
                    item.title?.trim().isNotEmpty == true
                        ? item.title!
                        : 'Lịch trình #${item.itineraryId}',
                  ),
                  subtitle: Text(
                    '${item.stopCount} điểm dừng · Phiên bản ${item.version}',
                  ),
                  selected: state.selectedId == item.itineraryId,
                  enabled: !state.sending,
                  onTap: () => cubit.select(item.itineraryId),
                ),
              if (state.hasMore)
                TextButton(
                  onPressed: state.loading || state.sending
                      ? null
                      : cubit.loadMore,
                  child: Text(
                    state.error != null ? 'Thử tải lại' : 'Tải thêm lịch trình',
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('share_itinerary_send'),
                onPressed:
                    state.sending ||
                        !state.items.any(
                          (item) => item.itineraryId == state.selectedId,
                        )
                    ? null
                    : cubit.share,
                icon: const Icon(Icons.send_outlined),
                label: Text(state.sending ? 'Đang chia sẻ…' : 'Chia sẻ'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class ItinerarySnapshotSheet extends StatefulWidget {
  const ItinerarySnapshotSheet({
    super.key,
    required this.shareId,
    required this.repository,
  });
  final String shareId;
  final ItineraryShareRepository repository;

  @override
  State<ItinerarySnapshotSheet> createState() => _ItinerarySnapshotSheetState();
}

class _ItinerarySnapshotSheetState extends State<ItinerarySnapshotSheet> {
  late Future<ItineraryShareSnapshot> _snapshot = widget.repository.snapshot(
    widget.shareId,
  );

  String _time(DateTime? value) {
    if (value == null) return 'Chưa có thời gian';
    final local = value.toLocal();
    return '${local.day}/${local.month}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          ListTile(
            title: const Text('Lịch trình chia sẻ'),
            trailing: IconButton(
              key: const Key('close-itinerary-snapshot'),
              tooltip: 'Đóng',
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ),
          Expanded(
            child: FutureBuilder<ItineraryShareSnapshot>(
              future: _snapshot,
              builder: (context, result) {
                if (result.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (result.hasError || result.data == null) {
                  final error = result.error;
                  return SingleChildScrollView(
                    child: ErrorView(
                      message: error is Failure
                          ? error.message
                          : 'Không thể tải lịch trình chia sẻ. Vui lòng thử lại.',
                      retryLabel: 'Thử lại',
                      onRetry: () => setState(() {
                        _snapshot = widget.repository.snapshot(widget.shareId);
                      }),
                    ),
                  );
                }
                final snapshot = result.data!;
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      snapshot.title,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Bản chỉ đọc · Phiên bản ${snapshot.itineraryVersion}\n'
                      'Chia sẻ lúc ${_time(snapshot.sharedAtUtc)}',
                    ),
                    const Divider(),
                    if (snapshot.items.isEmpty)
                      const Text('Lịch trình chưa có điểm dừng.'),
                    for (final item in snapshot.items)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          child: Text('${item.sequenceNo}'),
                        ),
                        title: Text(item.name),
                        subtitle: Text(
                          [
                            '${_time(item.arrivalUtc)} – ${_time(item.departureUtc)}',
                            'Dừng ${item.stayDurationMinutes} phút',
                            if (item.address?.trim().isNotEmpty == true)
                              item.address!,
                            if (item.latitude != null && item.longitude != null)
                              '${item.latitude}, ${item.longitude}',
                          ].join('\n'),
                        ),
                        isThreeLine: true,
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
