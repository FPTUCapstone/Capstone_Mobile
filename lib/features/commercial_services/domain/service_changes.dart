typedef ChangeTerms = ({
  num security,
  String? code,
  ({num perHour, int grace, num? cap})? policy,
});
typedef ChangeOption = ({
  int id,
  String name,
  num price,
  String unit,
  ChangeTerms? terms,
});
typedef ChangeDraft = ({
  DateTime start,
  DateTime? end,
  int quantity,
  int serviceId,
  int? guests,
  String note,
});
typedef ChangeItem = ({
  int id,
  String by,
  String status,
  DateTime expiresAt,
  String name,
  ChangeDraft previous,
  ChangeDraft proposed,
  num oldAmount,
  num amount,
  num refund,
  num due,
  bool extension,
  String? reason,
  ChangeTerms? terms,
  Set<String> actions,
});
typedef ChangeView = ({
  int id,
  String version,
  String category,
  String name,
  ChangeDraft current,
  num total,
  num prepaid,
  String? mode,
  List<ChangeOption> options,
  List<ChangeItem> changes,
});

abstract interface class ServiceChangesRepository {
  Future<ChangeView> read(int id);
  Future<ChangeView> propose(
    ChangeView view,
    ChangeDraft draft,
    ChangeOption? option,
  );
  Future<ChangeView> decide(
    ChangeView view,
    int id,
    String decision,
    String reason,
  );
}

final class ServiceChanges {
  const ServiceChanges(this._repository);
  final ServiceChangesRepository _repository;
  Future<ChangeView> read(int id) => _repository.read(id);
  Future<ChangeView> propose(ChangeView view, ChangeDraft draft) {
    final error = validate(view, draft);
    if (error != null) throw ArgumentError(error);
    final option = view.options
        .where((o) => o.id == draft.serviceId)
        .firstOrNull;
    return _repository.propose(view, draft, option);
  }

  Future<ChangeView> decide(
    ChangeView view,
    int id,
    String decision,
    String reason,
  ) {
    final change = view.changes.where((c) => c.id == id).singleOrNull;
    if (change == null ||
        !change.actions.contains(decision) ||
        reason.trim().length > 600) {
      throw ArgumentError('Invalid change decision');
    }
    return _repository.decide(view, id, decision, reason.trim());
  }

  static String? validate(ChangeView view, ChangeDraft draft) {
    final old = view.current;
    final end = draft.end;
    final guests = draft.guests;
    final hotel = view.category == 'Hotel';
    final extend = view.mode == 'extend';
    if (!extend && view.mode != 'any') return 'Đơn chưa thể thay đổi.';
    if (draft.note.trim().length > 600 ||
        draft.quantity < 1 ||
        draft.quantity > 2147483647) {
      return 'Kiểm tra số lượng và ghi chú.';
    }
    if (draft.serviceId != old.serviceId &&
        !view.options.any((o) => o.id == draft.serviceId)) {
      return 'Dịch vụ không hợp lệ.';
    }
    if (guests != null && (!hotel || extend || guests < 1 || guests > 50) ||
        hotel && !extend && old.guests != null && guests == null) {
      return 'Số khách lưu trú phải từ 1 đến 50.';
    }
    final same =
        draft.start == old.start &&
        draft.quantity == old.quantity &&
        draft.serviceId == old.serviceId;
    if (extend &&
        (!same || old.end == null || end == null || !end.isAfter(old.end!))) {
      return 'Chỉ được gia hạn sau giờ kết thúc hiện tại.';
    }
    if (!extend && !draft.start.isAfter(DateTime.now())) {
      return 'Thời gian bắt đầu phải ở tương lai.';
    }
    if (same && end == old.end && (guests == null || guests == old.guests)) {
      return 'Hãy chọn thông tin cần thay đổi.';
    }
    if (end == null && old.end != null) return 'Chọn thời gian kết thúc.';
    if (end != null) {
      final duration = end.difference(draft.start);
      if (duration <= Duration.zero) return 'Kết thúc phải sau khi bắt đầu.';
      if (hotel && (duration + const Duration(hours: 2)).inDays > 30) {
        return 'Chỉ được lưu trú tối đa 30 đêm.';
      }
      if (view.category == 'Vehicle' &&
          (duration < const Duration(hours: 1) ||
              duration > const Duration(days: 30))) {
        return 'Thời lượng thuê xe từ 1 giờ đến 30 ngày.';
      }
      if (view.category == 'Restaurant' &&
          (duration < const Duration(minutes: 30) ||
              duration > const Duration(hours: 6))) {
        return 'Thời lượng đặt bàn từ 30 phút đến 6 giờ.';
      }
    }
    return null;
  }
}
