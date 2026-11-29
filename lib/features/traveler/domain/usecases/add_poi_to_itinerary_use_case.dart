import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_summary.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_list_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/services/itinerary_stops.dart';
import 'package:uuid/uuid.dart';

final class AddPoiToItineraryUseCase {
  const AddPoiToItineraryUseCase(this._list, this._itineraries);

  final ItineraryListRepository _list;
  final ItineraryRepository _itineraries;

  Future<ItinerarySummaryPage> list(int page) => _list.listMine(page: page);

  Future<ItineraryDetail> call(int itineraryId, int poiId) async {
    final itinerary = await _itineraries.getById(itineraryId);
    if (!itinerary.canEdit || itinerary.schedulingRequestId <= 0) {
      throw const ConflictFailure('Lịch trình này hiện không thể chỉnh sửa.');
    }
    final stops = ItineraryStops.current(itinerary);
    if (stops.any((stop) => stop.poiId == poiId)) {
      throw const ConflictFailure('Địa điểm này đã có trong lịch trình.');
    }
    if (stops.length >= 20) {
      throw const ConstraintFailure('Lịch trình đã có tối đa 20 điểm dừng.');
    }
    return _itineraries.updateStops(
      itineraryId: itinerary.itineraryId,
      stops: [
        ...stops,
        ItineraryStop(poiId: poiId),
      ],
      idempotencyKey: const Uuid().v4(),
      requireCurrentVersion: true,
    );
  }
}
