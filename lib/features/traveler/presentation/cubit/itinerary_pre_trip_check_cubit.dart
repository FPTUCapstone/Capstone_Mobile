import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_pre_trip_check.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_pre_trip_check_repository.dart';

/// [check] is `null` until the backend answered with one; loading, failure and
/// "not due" all show nothing.
final class ItineraryPreTripCheckState extends Equatable {
  const ItineraryPreTripCheckState({this.check});

  final ItineraryPreTripCheck? check;

  @override
  List<Object?> get props => [check];
}

/// TM-234 spec §9: asks for the pre-trip check of an Active itinerary whose
/// first visit is today or tomorrow (Vietnam time), once per version, so a
/// stop swap (a new version) is checked again.
final class ItineraryPreTripCheckCubit
    extends Cubit<ItineraryPreTripCheckState> {
  ItineraryPreTripCheckCubit({
    required ItineraryPreTripCheckRepository? repository,
    DateTime Function()? now,
  }) : _repository = repository,
       _now = now ?? DateTime.now,
       super(const ItineraryPreTripCheckState());

  /// Vietnam has no daylight saving.
  static const _vietnamOffset = Duration(hours: 7);

  final ItineraryPreTripCheckRepository? _repository;
  final DateTime Function() _now;
  int? _requestedId;

  Future<void> load(ItineraryDetail detail) async {
    final repository = _repository;
    if (repository == null || !isDue(detail, _now())) {
      _requestedId = null;
      if (state.check != null) emit(const ItineraryPreTripCheckState());
      return;
    }
    final itineraryId = detail.itineraryId;
    if (_requestedId == itineraryId) return;
    _requestedId = itineraryId;
    if (state.check != null) emit(const ItineraryPreTripCheckState());

    ItineraryPreTripCheck? check;
    try {
      check = await repository.getPreTripCheck(itineraryId);
    } catch (_) {
      check = null;
    }
    if (isClosed || _requestedId != itineraryId || check == null) return;
    emit(ItineraryPreTripCheckState(check: check));
  }

  static bool isDue(ItineraryDetail detail, DateTime now) {
    if (detail.status != 'Active') return false;
    final firstVisit = detail.items
        .where((item) => item.itemKind == ItineraryItemKind.visit)
        .firstOrNull;
    if (firstVisit == null) return false;
    final tripDay = _vietnamDay(firstVisit.plannedArrival);
    final today = _vietnamDay(now);
    final tomorrow = today.add(const Duration(days: 1));
    return tripDay == today || tripDay == tomorrow;
  }

  static DateTime _vietnamDay(DateTime instant) {
    final local = instant.toUtc().add(_vietnamOffset);
    return DateTime.utc(local.year, local.month, local.day);
  }
}
