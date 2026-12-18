import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/core/utils/trip_time_format.dart';
import 'package:trip_mate_mobile/features/poi/presentation/theme/poi_palette.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/usecases/add_poi_to_itinerary_use_case.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/itinerary_text.dart';

class AddPoiToItineraryDialog extends StatefulWidget {
  const AddPoiToItineraryDialog({
    required this.poiId,
    required this.addPoi,
    this.poiName,
    this.onCreateItinerary,
    super.key,
  });

  final int poiId;
  final AddPoiToItineraryUseCase addPoi;
  final String? poiName;
  final VoidCallback? onCreateItinerary;

  @override
  State<AddPoiToItineraryDialog> createState() =>
      _AddPoiToItineraryDialogState();
}

class _AddPoiToItineraryDialogState extends State<AddPoiToItineraryDialog> {
  final _trips = <int, ItinerarySummary>{};
  final _searchController = TextEditingController();
  String _searchQuery = '';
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

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
    FocusManager.instance.primaryFocus?.unfocus();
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

  List<_ItineraryDateGroup> _buildGroupedTrips() {
    final normalizedQuery = _normalize(_searchQuery);
    final filtered = _trips.values
        .where((trip) {
          if (normalizedQuery.isEmpty) return true;
          final buffer = StringBuffer()
            ..write(formatItineraryPickerTitle(trip))
            ..write(' ')
            ..write(trip.title ?? '')
            ..write(' ')
            ..write(trip.previewStopNames.join(' '))
            ..write(' ')
            ..write(itineraryStatusLabel(trip.status));
          if (trip.validFrom != null) {
            final vn = tripLocalTime(trip.validFrom!);
            buffer
              ..write(' ')
              ..write(vietnameseShortDate(trip.validFrom!))
              ..write(
                ' ${vn.day.toString().padLeft(2, '0')}/${vn.month.toString().padLeft(2, '0')}/${vn.year}',
              );
          }
          return _normalize(buffer.toString()).contains(normalizedQuery);
        })
        .toList(growable: false);

    final byDay = <String, List<ItinerarySummary>>{};
    final labels = <String, String>{};
    for (final trip in filtered) {
      final key = _dayKey(trip.validFrom);
      byDay.putIfAbsent(key, () => []).add(trip);
      labels.putIfAbsent(key, () => _dayLabel(trip.validFrom));
    }

    final sortedKeys = byDay.keys.toList()
      ..sort((a, b) {
        if (a == _undatedKey) return 1;
        if (b == _undatedKey) return -1;
        return b.compareTo(a);
      });

    return [
      for (final key in sortedKeys)
        _ItineraryDateGroup(label: labels[key]!, trips: byDay[key]!),
    ];
  }

  static const _undatedKey = '0000-00-00';

  static String _dayKey(DateTime? utc) {
    if (utc == null) return _undatedKey;
    final vn = tripLocalTime(utc);
    return '${vn.year.toString().padLeft(4, '0')}-'
        '${vn.month.toString().padLeft(2, '0')}-'
        '${vn.day.toString().padLeft(2, '0')}';
  }

  static String _dayLabel(DateTime? utc) {
    if (utc == null) return 'Chưa có ngày';
    final vn = tripLocalTime(utc);
    return '${vietnameseShortDate(utc)}/${vn.year}';
  }

  static String _normalize(String text) {
    final lower = text.trim().toLowerCase();
    if (lower.isEmpty) return '';
    const map = {
      'à': 'a',
      'á': 'a',
      'ạ': 'a',
      'ả': 'a',
      'ã': 'a',
      'â': 'a',
      'ầ': 'a',
      'ấ': 'a',
      'ậ': 'a',
      'ẩ': 'a',
      'ẫ': 'a',
      'ă': 'a',
      'ằ': 'a',
      'ắ': 'a',
      'ặ': 'a',
      'ẳ': 'a',
      'ẵ': 'a',
      'è': 'e',
      'é': 'e',
      'ẹ': 'e',
      'ẻ': 'e',
      'ẽ': 'e',
      'ê': 'e',
      'ề': 'e',
      'ế': 'e',
      'ệ': 'e',
      'ể': 'e',
      'ễ': 'e',
      'ì': 'i',
      'í': 'i',
      'ị': 'i',
      'ỉ': 'i',
      'ĩ': 'i',
      'ò': 'o',
      'ó': 'o',
      'ọ': 'o',
      'ỏ': 'o',
      'õ': 'o',
      'ô': 'o',
      'ồ': 'o',
      'ố': 'o',
      'ộ': 'o',
      'ổ': 'o',
      'ỗ': 'o',
      'ơ': 'o',
      'ờ': 'o',
      'ớ': 'o',
      'ợ': 'o',
      'ở': 'o',
      'ỡ': 'o',
      'ù': 'u',
      'ú': 'u',
      'ụ': 'u',
      'ủ': 'u',
      'ũ': 'u',
      'ư': 'u',
      'ừ': 'u',
      'ứ': 'u',
      'ự': 'u',
      'ử': 'u',
      'ữ': 'u',
      'ỳ': 'y',
      'ý': 'y',
      'ỵ': 'y',
      'ỷ': 'y',
      'ỹ': 'y',
      'đ': 'd',
    };
    final out = StringBuffer();
    for (final rune in lower.runes) {
      final ch = String.fromCharCode(rune);
      out.write(map[ch] ?? ch);
    }
    return out.toString();
  }

  @override
  Widget build(BuildContext context) {
    final groups = _buildGroupedTrips();
    final theme = Theme.of(context);
    final maxBodyHeight = MediaQuery.sizeOf(context).height * 0.55;

    return PopScope(
      canPop: !_saving,
      child: AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        actionsPadding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Thêm vào lịch trình',
              style: theme.textTheme.titleMedium?.copyWith(
                color: PoiPalette.navy,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (widget.poiName case final name?
                when name.trim().isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                name.trim(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: PoiPalette.muted,
                ),
              ),
            ],
          ],
        ),
        content: SizedBox(
          width: 440,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxBodyHeight),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_loading || _saving)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: LinearProgressIndicator(color: PoiPalette.teal),
                  ),
                if (_trips.isNotEmpty) ...[
                  TextField(
                    key: const Key('add-poi-itinerary-search'),
                    controller: _searchController,
                    onChanged: (value) => setState(() => _searchQuery = value),
                    decoration: InputDecoration(
                      hintText: 'Tìm theo tên, địa điểm hoặc ngày…',
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      prefixIcon: const Icon(
                        Icons.search,
                        size: 18,
                        color: PoiPalette.muted,
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Xóa tìm kiếm',
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                              icon: const Icon(Icons.close_rounded, size: 16),
                            )
                          : null,
                      filled: true,
                      fillColor: PoiPalette.background,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: PoiPalette.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: PoiPalette.line),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_error case final error?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      error,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!_loading && !_hasMore && _trips.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Bạn chưa có lịch trình có thể chỉnh sửa.',
                            ),
                          )
                        else if (_trips.isNotEmpty && groups.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text('Không tìm thấy lịch trình phù hợp.'),
                          )
                        else
                          for (final group in groups) ...[
                            Padding(
                              padding: const EdgeInsets.only(top: 6, bottom: 4),
                              child: Text(
                                group.label,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: PoiPalette.tealDark,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            for (final trip in group.trips)
                              _ItineraryPickerRow(
                                trip: trip,
                                enabled: !_saving && !_loading,
                                onTap: () => _add(trip.itineraryId),
                              ),
                          ],
                        if (_hasMore && !_loading)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton(
                              onPressed: _saving ? null : _load,
                              child: Text(
                                _page == 0 ? 'Thử lại' : 'Tải thêm lịch trình',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (widget.onCreateItinerary != null)
            TextButton.icon(
              key: const Key('add-poi-create-itinerary'),
              onPressed: _saving
                  ? null
                  : () {
                      Navigator.of(context).pop();
                      widget.onCreateItinerary!();
                    },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Tạo lịch trình mới'),
              style: TextButton.styleFrom(foregroundColor: PoiPalette.teal),
            ),
          TextButton(
            onPressed: _saving ? null : () => Navigator.of(context).pop(),
            child: const Text('Hủy'),
          ),
        ],
      ),
    );
  }
}

class _ItineraryDateGroup {
  const _ItineraryDateGroup({required this.label, required this.trips});

  final String label;
  final List<ItinerarySummary> trips;
}

class _ItineraryPickerRow extends StatelessWidget {
  const _ItineraryPickerRow({
    required this.trip,
    required this.enabled,
    required this.onTap,
  });

  final ItinerarySummary trip;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final timeSpan = trip.validFrom != null && trip.validTo != null
        ? '${tripClock(trip.validFrom!)}–${tripClock(trip.validTo!)}'
        : null;
    final metaParts = <String>[
      '${trip.stopCount} điểm',
      itineraryStatusLabel(trip.status),
      ?timeSpan,
    ];
    final routePreview = formatRoutePreview(
      trip.previewStopNames,
      trip.stopCount,
    );

    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      title: Text(
        formatItineraryPickerTitle(trip),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: PoiPalette.navy,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            metaParts.join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: PoiPalette.muted),
          ),
          if (routePreview != null)
            Text(
              routePreview,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: PoiPalette.tealDark,
                fontSize: 11.5,
              ),
            ),
        ],
      ),
      trailing: const Icon(
        Icons.add_circle_outline_rounded,
        color: PoiPalette.teal,
        size: 22,
      ),
      enabled: enabled,
      onTap: onTap,
    );
  }
}
