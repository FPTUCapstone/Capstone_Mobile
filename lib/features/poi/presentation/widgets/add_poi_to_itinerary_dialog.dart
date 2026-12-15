import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';

class AddPoiToItineraryDialog extends StatefulWidget {
  const AddPoiToItineraryDialog({
    required this.poiId,
    required this.addPoi,
    super.key,
  });
  final int poiId;
  final AddPoiToItineraryUseCase addPoi;

  @override
  State<AddPoiToItineraryDialog> createState() =>
      _AddPoiToItineraryDialogState();
}

class _AddPoiToItineraryDialogState extends State<AddPoiToItineraryDialog> {
  final _trips = <int, ItinerarySummary>{};
  int _page = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading || _saving) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.addPoi.list(_page + 1);
      if (!mounted) return;
      setState(() {
        for (final trip in result.items) {
          if (trip.canManage &&
              !trip.isTripInProgress &&
              (trip.schedulingRequestId ?? 0) > 0) {
            _trips[trip.itineraryId] = trip;
          }
        }
        _page = result.page;
        _hasMore =
            result.items.isNotEmpty &&
            result.page * result.pageSize < result.totalCount;
      });
    } on Failure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(int id) async {
    if (_saving || _loading) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final result = await widget.addPoi(id, widget.poiId);
      if (mounted) Navigator.of(context).pop(result.itineraryId);
    } on Failure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      scrollable: true,
      title: const Text('Chọn lịch trình để thêm địa điểm'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_loading || _saving) const LinearProgressIndicator(),
            if (_error case final error?) Text(error),
            if (!_loading && !_hasMore && _trips.isEmpty)
              const Text('Bạn chưa có lịch trình có thể chỉnh sửa.'),
            for (final trip in _trips.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(formatItineraryPickerTitle(trip)),
                trailing: const Icon(Icons.add),
                enabled: !_saving && !_loading,
                onTap: () => _add(trip.itineraryId),
              ),
            if (_hasMore && !_loading)
              TextButton(
                onPressed: _saving ? null : _load,
                child: Text(_page == 0 ? 'Thử lại' : 'Tải thêm lịch trình'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
      ],
    ),
  );
}
