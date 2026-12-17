import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_failure.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/entities/booking_cancellation_preview.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/repositories/booking_cancellation_repository.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/cancel_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/domain/usecases/get_booking_cancellation_preview_use_case.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/presentation/cubit/booking_cancellation_cubit.dart';
import 'package:trip_mate_mobile/features/booking_cancellation/presentation/cubit/booking_cancellation_state.dart';

const _group = [
  BookingCancellationParticipant(
    participantId: 11,
    fullName: 'An',
    participantType: 'Adult',
    isCancelled: false,
    paidShare: 900000,
  ),
  BookingCancellationParticipant(
    participantId: 12,
    fullName: 'Binh',
    participantType: 'Adult',
    isCancelled: false,
    paidShare: 900000,
  ),
  BookingCancellationParticipant(
    participantId: 13,
    fullName: 'Cuc',
    participantType: 'Child',
    isCancelled: false,
    paidShare: 450000,
  ),
];

BookingCancellationPreview preview({
  bool canCancel = true,
  String? blockingReasonCode,
  double estimatedRefundAmount = 300000,
  bool partial = false,
  String scope = 'Full',
}) => BookingCancellationPreview(
  bookingId: 42,
  tourTitle: 'Hoi An Lantern Tour',
  bookingStatus: 'Confirmed',
  paymentStatus: 'Paid',
  totalAmount: 1000000,
  canCancel: canCancel,
  blockingReasonCode: blockingReasonCode,
  estimatedRefundAmount: estimatedRefundAmount,
  refundStatus: estimatedRefundAmount > 0 ? 'Pending' : 'NotRequired',
  participants: partial ? _group : const [],
  partialCancellationAvailable: partial,
  scope: scope,
);

final class FakeBookingCancellationRepository
    implements BookingCancellationRepository {
  final List<Object> previewReads = [];
  final List<Object?> cancelCalls = [];
  final List<String> idempotencyKeysSeen = [];
  final List<List<int>?> previewSelections = [];
  final List<List<int>?> cancelSelections = [];

  @override
  Future<BookingCancellationPreview> getPreview(
    int bookingId, {
    List<int>? participantIds,
  }) async {
    previewSelections.add(participantIds);
    // The last queued answer is reused, so intermediate selections still get a preview.
    final next = previewReads.length > 1
        ? previewReads.removeAt(0)
        : previewReads.first;
    if (next is BookingCancellationFailure) throw next;
    return next as BookingCancellationPreview;
  }

  @override
  Future<void> cancel(
    int bookingId, {
    String? reasonCategory,
    String? reasonDetail,
    required bool confirmed,
    required String idempotencyKey,
    List<int>? participantIds,
  }) async {
    idempotencyKeysSeen.add(idempotencyKey);
    cancelSelections.add(participantIds);
    final next = cancelCalls.removeAt(0);
    if (next is BookingCancellationFailure) throw next;
  }
}

BookingCancellationCubit buildCubit(
  FakeBookingCancellationRepository repository, {
  int bookingId = 42,
}) => BookingCancellationCubit(
  bookingId: bookingId,
  getPreview: GetBookingCancellationPreviewUseCase(repository),
  cancel: CancelBookingUseCase(repository),
);

void main() {
  late FakeBookingCancellationRepository repository;

  setUp(() {
    repository = FakeBookingCancellationRepository();
  });

  test('loads the preview and becomes ready', () async {
    repository.previewReads.add(preview());
    final cubit = buildCubit(repository);

    await cubit.load();

    expect(cubit.state.phase, BookingCancellationPhase.ready);
    expect(cubit.state.preview?.estimatedRefundAmount, 300000);
    expect(cubit.state.canSubmit, isTrue);
  });

  test('goes to failure phase when the preview fails to load', () async {
    repository.previewReads.add(
      const BookingCancellationFailure(BookingCancellationFailureKind.notFound),
    );
    final cubit = buildCubit(repository);

    await cubit.load();

    expect(cubit.state.phase, BookingCancellationPhase.failure);
    expect(cubit.state.failure, BookingCancellationFailureKind.notFound);
  });

  test(
    'a refund above zero can be submitted without ticking confirmation',
    () async {
      repository.previewReads.add(preview());
      final cubit = buildCubit(repository);
      await cubit.load();

      expect(cubit.state.needsConfirmation, isFalse);
      expect(cubit.state.canSubmit, isTrue);
    },
  );

  test(
    'a zero refund blocks submission at the cubit level until confirmed is ticked',
    () async {
      repository.previewReads.add(
        preview(
          blockingReasonCode: 'booking.cancellation.confirmation_required',
          estimatedRefundAmount: 0,
        ),
      );
      final cubit = buildCubit(repository);
      await cubit.load();

      expect(cubit.state.needsConfirmation, isTrue);
      expect(cubit.state.canSubmit, isFalse);

      cubit.toggleConfirmed(true);

      expect(cubit.state.canSubmit, isTrue);
    },
  );

  test('submit succeeds and reaches the success phase', () async {
    repository.previewReads.add(preview());
    repository.cancelCalls.add(null);
    final cubit = buildCubit(repository);
    await cubit.load();

    await cubit.submit();

    expect(cubit.state.phase, BookingCancellationPhase.success);
  });

  test('the idempotency key does not change between submit attempts', () async {
    repository.previewReads.add(preview());
    repository.cancelCalls.addAll([
      const BookingCancellationFailure(BookingCancellationFailureKind.system),
      null,
    ]);
    final cubit = buildCubit(repository);
    await cubit.load();

    await cubit.submit();
    await cubit.submit();

    expect(repository.idempotencyKeysSeen, hasLength(2));
    expect(
      repository.idempotencyKeysSeen[0],
      repository.idempotencyKeysSeen[1],
    );
  });

  test('a failed submit keeps the preview so the user can retry', () async {
    repository.previewReads.add(preview());
    repository.cancelCalls.add(
      const BookingCancellationFailure(BookingCancellationFailureKind.system),
    );
    final cubit = buildCubit(repository);
    await cubit.load();

    await cubit.submit();

    expect(cubit.state.phase, BookingCancellationPhase.failure);
    expect(cubit.state.preview, isNotNull);
    expect(cubit.state.failure, BookingCancellationFailureKind.system);
  });

  group('BR-158 partial cancellation', () {
    test(
      'selecting a traveller previews and cancels only that traveller',
      () async {
        repository.previewReads
          ..add(preview(partial: true))
          ..add(
            preview(
              partial: true,
              scope: 'Partial',
              estimatedRefundAmount: 900000,
            ),
          );
        repository.cancelCalls.add('ok');
        final cubit = buildCubit(repository);
        await cubit.load();

        cubit.setMode(BookingCancellationMode.partial);
        cubit.toggleParticipant(12);
        await Future<void>.delayed(Duration.zero);

        expect(repository.previewSelections.last, [12]);
        expect(cubit.state.effectivePreview?.estimatedRefundAmount, 900000);
        expect(cubit.state.canSubmit, isTrue);

        await cubit.submit();

        expect(cubit.state.phase, BookingCancellationPhase.success);
        expect(repository.cancelSelections.single, [12]);
      },
    );

    test('selecting every remaining traveller blocks submission', () async {
      repository.previewReads.add(preview(partial: true));
      final cubit = buildCubit(repository);
      await cubit.load();

      cubit.setMode(BookingCancellationMode.partial);
      cubit
        ..toggleParticipant(11)
        ..toggleParticipant(12)
        ..toggleParticipant(13);
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.selectionCoversAll, isTrue);
      expect(cubit.state.canSubmit, isFalse);
    });

    test('partial mode is unavailable when the server says so', () async {
      repository.previewReads.add(preview());
      final cubit = buildCubit(repository);
      await cubit.load();

      cubit.setMode(BookingCancellationMode.partial);

      expect(cubit.state.mode, BookingCancellationMode.full);
    });

    test('a different selection uses a new idempotency key', () async {
      repository.previewReads
        ..add(preview(partial: true))
        ..add(preview(partial: true, scope: 'Partial'))
        ..add(preview(partial: true, scope: 'Partial'));
      repository.cancelCalls
        ..add(
          const BookingCancellationFailure(
            BookingCancellationFailureKind.system,
          ),
        )
        ..add('ok');
      final cubit = buildCubit(repository);
      await cubit.load();
      cubit.setMode(BookingCancellationMode.partial);
      cubit.toggleParticipant(11);
      await Future<void>.delayed(Duration.zero);
      await cubit.submit();

      cubit.toggleParticipant(12);
      await Future<void>.delayed(Duration.zero);
      cubit.toggleParticipant(11);
      await Future<void>.delayed(Duration.zero);
      await cubit.submit();

      expect(repository.idempotencyKeysSeen, hasLength(2));
      expect(repository.idempotencyKeysSeen.toSet(), hasLength(2));
      expect(repository.cancelSelections.last, [12]);
    });
  });
}
