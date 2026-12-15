import 'package:flutter/material.dart';
import 'package:trip_mate_mobile/app/theme/app_spacing.dart';
import 'package:trip_mate_mobile/app/theme/coastal_palette.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/multi_day_trip.dart';

/// Bottom sheet letting the Traveler pick an active hotel/stay for a 2-4 day
/// trip (`lodgingPoiId`). Uses `StayRepository.catalog` (`GET /api/v1/stays`).
Future<TripPlace?> showLodgingPickerSheet(
  BuildContext context, {
  required StayRepository repository,
  Set<int> excludedPoiIds = const {},
}) {
  return showModalBottomSheet<TripPlace>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _LodgingPickerSheet(
      repository: repository,
      excludedPoiIds: excludedPoiIds,
    ),
  );
}

final class _LodgingPickerSheet extends StatefulWidget {
  const _LodgingPickerSheet({
    required this.repository,
    required this.excludedPoiIds,
  });

  final StayRepository repository;
  final Set<int> excludedPoiIds;

  @override
  State<_LodgingPickerSheet> createState() => _LodgingPickerSheetState();
}

class _LodgingPickerSheetState extends State<_LodgingPickerSheet> {
  final _queryController = TextEditingController();
  List<StayFacility> _items = const [];
  bool _loading = true;
  String? _error;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _search([String? query]) async {
    final requestId = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await widget.repository.catalog(query: query);
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items = results;
        _loading = false;
      });
    } catch (_) {
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _error = 'Không thể tải danh sách nơi ở. Vui lòng thử lại.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = CoastalPalette.of(context);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Chọn nơi ở (khách sạn / lưu trú)',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('lodging_search_input'),
                controller: _queryController,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: 'Tìm tên khách sạn, khu lưu trú...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: IconButton(
                    icon: const Icon(Icons.arrow_forward),
                    onPressed: () => _search(_queryController.text),
                  ),
                ),
                onSubmitted: _search,
              ),
              const SizedBox(height: 10),
              if (_loading) const LinearProgressIndicator(),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(error, style: TextStyle(color: palette.error)),
                      const SizedBox(height: 6),
                      OutlinedButton(
                        onPressed: () => _search(_queryController.text),
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: _items.isEmpty && !_loading && _error == null
                    ? Center(
                        child: Text(
                          'Không tìm thấy nơi ở phù hợp.',
                          style: TextStyle(color: palette.secondary),
                        ),
                      )
                    : ListView.separated(
                        itemCount: _items.length,
                        separatorBuilder: (_, _) =>
                            Divider(color: palette.border, height: 1),
                        itemBuilder: (context, index) {
                          final stay = _items[index];
                          final blocked = widget.excludedPoiIds.contains(
                            stay.poiId,
                          );
                          return ListTile(
                            key: Key('lodging_option_${stay.poiId}'),
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.hotel_outlined,
                              color: blocked
                                  ? palette.secondary
                                  : palette.primary,
                            ),
                            title: Text(stay.name),
                            subtitle: Text(
                              blocked
                                  ? 'Đang nằm trong danh sách điểm tham quan'
                                  : (stay.address?.trim().isNotEmpty == true
                                        ? stay.address!
                                        : 'Cơ sở lưu trú'),
                            ),
                            enabled: !blocked,
                            onTap: blocked
                                ? null
                                : () => Navigator.of(context).pop(
                                    TripPlace(
                                      poiId: stay.poiId,
                                      name: stay.name,
                                    ),
                                  ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
