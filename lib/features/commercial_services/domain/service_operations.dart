typedef ServiceEntry = ({
  String action,
  String role,
  DateTime at,
  String note,
  num amount,
});
typedef ChargeLine = ({String name, num quantity, num total});
typedef ServiceLatePolicy = ({num perHour, int graceMinutes, num? cap});

const travelerActions = {
  'request',
  'withdraw',
  'unserved',
  'receive',
  'dispute',
  'agree',
  'paid',
  'received',
  'contest',
  'complain',
};
bool needsExplanation(String action) =>
    !const {'receive', 'agree', 'received', 'withdraw'}.contains(action);

bool supportsTravelerAction(String category, String action) {
  if (!travelerActions.contains(action)) return false;
  return switch (action) {
    'request' || 'withdraw' => category == 'Vehicle',
    'receive' || 'received' => category != 'Restaurant',
    _ => true,
  };
}

final class ServiceRecord {
  const ServiceRecord({
    required this.id,
    required this.version,
    required this.name,
    required this.stage,
    required this.actions,
    this.category = 'Vehicle',
    this.guests,
    this.policy,
    this.holdMinutes,
    this.refundAmount = 0,
    this.refundSettled = 0,
    this.security = 0,
    this.deduction = 0,
    this.balance = 0,
    this.bill = 0,
    this.due = 0,
    this.collected = 0,
    this.paid = 0,
    this.total = 0,
    this.lateFee = 0,
    this.reported = false,
    this.issue,
    this.entries = const [],
    this.lines = const [],
    this.endsAt,
    this.startsAt,
    this.added = 0,
    this.outstanding = 0,
    this.preview = 0,
  });
  final int id;
  final String category;
  final int? guests, holdMinutes;
  final ServiceLatePolicy? policy;
  final num refundAmount, refundSettled;
  bool get restaurant => category == 'Restaurant';
  bool get hotel => category == 'Hotel';
  num get pendingRefund => refundAmount - refundSettled;
  num get netPrepaid => paid - refundAmount;
  num get excessPrepaid =>
      restaurant && netPrepaid > bill ? netPrepaid - bill : 0;
  final String version, name, stage;
  final Set<String> actions;
  final num security,
      deduction,
      balance,
      bill,
      due,
      collected,
      paid,
      total,
      lateFee,
      added,
      outstanding,
      preview;
  final bool reported;
  final String? issue;
  final DateTime? startsAt, endsAt;
  final List<ServiceEntry> entries;
  final List<ChargeLine> lines;
  num get refundable => security - deduction;
  // The server sets Due only after the traveler agrees to the return statement.
  num get estimatedDue => restaurant
      ? (bill > netPrepaid ? bill - netPrepaid : 0)
      : (bill > deduction ? bill - deduction : 0) + added;
  bool allows(String action) =>
      issue == null &&
      supportsTravelerAction(category, action) &&
      actions.contains(action);
}

abstract interface class ServiceOperationsRepository {
  Future<ServiceRecord?> read(int id);
  Future<ServiceRecord> apply(
    int id,
    String version,
    String action,
    String note,
  );
}

final class ServiceOperations {
  const ServiceOperations(this._repo);
  final ServiceOperationsRepository _repo;
  Future<ServiceRecord?> read(int id) => _repo.read(id);
  Future<ServiceRecord> submit(
    ServiceRecord record,
    String action,
    String note,
  ) {
    final text = note.trim();
    if (!record.allows(action) ||
        text.length > 600 ||
        (needsExplanation(action) && text.length < 5)) {
      throw ArgumentError('Invalid service operation');
    }
    return _repo.apply(record.id, record.version, action, text);
  }
}
