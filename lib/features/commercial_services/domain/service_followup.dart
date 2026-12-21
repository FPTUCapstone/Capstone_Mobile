enum FollowupAction { accept, decline, received, dispute }

typedef SuggestedSlot = ({
  DateTime start,
  DateTime? end,
  DateTime proposed,
  DateTime? until,
  num original,
  num? quote,
});

typedef BookingRefund = ({
  bool pending,
  num total,
  num settled,
  num reported,
  String? reference,
  String? version,
  bool disputed,
});

final class ServiceFollowupData {
  const ServiceFollowupData(this.id, {this.slot, this.refund});
  final int id;
  final SuggestedSlot? slot;
  final BookingRefund? refund;

  bool allows(FollowupAction action) {
    if (id <= 0) return false;
    if (action == FollowupAction.accept || action == FollowupAction.decline) {
      final s = slot;
      final now = DateTime.now();
      if (s == null ||
          !s.proposed.isAfter(now) ||
          s.until?.isAfter(now) != true) {
        return false;
      }
      return action == FollowupAction.decline ||
          (s.quote != null && s.quote!.isFinite && s.quote! >= 0);
    }
    final r = refund;
    if (r == null ||
        !r.pending ||
        r.version?.trim().isNotEmpty != true ||
        r.total <= 0 ||
        r.settled < 0 ||
        r.settled >= r.total ||
        r.reported < 0 ||
        r.reported > r.total - r.settled) {
      return false;
    }
    return action == FollowupAction.received ? r.reported > 0 : !r.disputed;
  }
}

abstract interface class ServiceFollowupRepository {
  Future<int?> answer(int id, bool accept, num? quote);
  Future<void> review(int id, bool received, String version);
}

final class ServiceFollowup {
  const ServiceFollowup(this._repo);
  final ServiceFollowupRepository _repo;
  Future<int?> submit(ServiceFollowupData data, FollowupAction action) async {
    if (!data.allows(action)) throw StateError('Action unavailable');
    switch (action) {
      case FollowupAction.accept:
      case FollowupAction.decline:
        return _repo.answer(
          data.id,
          action == FollowupAction.accept,
          data.slot!.quote,
        );
      case FollowupAction.received:
      case FollowupAction.dispute:
        await _repo.review(
          data.id,
          action == FollowupAction.received,
          data.refund!.version!,
        );
        return null;
    }
  }
}
