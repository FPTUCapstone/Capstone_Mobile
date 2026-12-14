import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_suggestion.dart';

abstract interface class ItinerarySuggestionRepository {
  /// Up to five places for [kind]: restaurants to add after the item
  /// [itemId] (`food`), or replacements for the item [itemId] (`replace`).
  /// [indoorOnly] (TM-234, `replace` only): reviewed indoor places of any
  /// category, the bad-weather alternative.
  Future<ItinerarySuggestions> getSuggestions({
    required int itineraryId,
    required SuggestionKind kind,
    required int itemId,
    bool indoorOnly = false,
  });

  /// UC-10 fill prompt: the traveler answered the spare-time prompt (added
  /// places or said no). The server keeps it, so neither the web nor a later
  /// visit asks again until an edit frees time or the plan is regenerated.
  Future<void> closeFillPrompt(int itineraryId);
}
