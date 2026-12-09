import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/booking/data/models/booking_parsers.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_contact.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/participant_type.dart';
import 'package:trip_mate_mobile/features/booking/domain/repositories/booking_repository.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/create_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contact_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contract_pdf_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/quote_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/presentation/cubit/book_tour_cubit.dart';
import 'package:trip_mate_mobile/features/payment/data/models/payment_models.dart';
import 'package:trip_mate_mobile/features/payment/domain/entities/payment_link.dart';
import 'package:trip_mate_mobile/features/payment/domain/repositories/payment_repository.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/cancel_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/complete_mock_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/create_or_reuse_payment_use_case.dart';
import 'package:trip_mate_mobile/features/payment/domain/usecases/get_booking_payment_status_use_case.dart';
import 'package:trip_mate_mobile/features/payment/presentation/cubit/payment_cubit.dart';
import 'package:trip_mate_mobile/features/payment/presentation/pages/payment_page.dart';
import 'package:trip_mate_mobile/features/trip_history/data/models/trip_records_json.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/entities/reviewable_record_ref.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/entities/trip_enums.dart';
import 'package:trip_mate_mobile/features/trip_history/domain/entities/trip_record.dart';
import 'package:trip_mate_mobile/features/trip_history/presentation/widgets/trip_history_card.dart';

final class _DepositFakeBookingRepository implements BookingRepository {
  _DepositFakeBookingRepository({this.depositEligible = true});

  bool depositEligible;
  final quotedPlans = <BookingPaymentPlan>[];
  final createdPlans = <BookingPaymentPlan>[];

  @override
  Future<BookingContact> getBookingContact() async => const BookingContact(
    fullName: 'Nguyen Van A',
    phoneNumber: '0912345678',
    email: 'a@example.com',
  );

  @override
  Future<BookingQuote> quote({
    required String tourScheduleId,
    required ParticipantCounts participantCounts,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  }) async {
    quotedPlans.add(paymentPlan);
    final effectivePlan = depositEligible
        ? paymentPlan
        : BookingPaymentPlan.full;
    return BookingQuote(
      tourId: '45',
      tourScheduleId: tourScheduleId,
      currency: 'VND',
      participantCounts: participantCounts,
      priceBreakdown: [
        QuotePriceLine(
          participantType: ParticipantType.adult,
          quantity: participantCounts.adult,
          unitPrice: 1000000,
          lineAmount: participantCounts.adult * 1000000,
        ),
      ],
      subtotalAmount: participantCounts.adult * 1000000,
      discountAmount: 0,
      totalAmount: participantCounts.adult * 1000000,
      remainingSlots: 8,
      allowDeposit: true,
      depositEligible: depositEligible,
      depositPercent: 30,
      selectedPaymentPlan: effectivePlan,
      depositAmount: 300000,
      balanceAmount: 700000,
      amountDueNow: effectivePlan == BookingPaymentPlan.deposit
          ? 300000
          : 1000000,
      balanceDueAtUtc: DateTime.utc(2026, 12, 15, 0, 0),
      balanceDueDaysBeforeDeparture: 5,
    );
  }

  @override
  Future<Uint8List> getContractPdf(String id, {String? versionId}) async =>
      Uint8List(0);

  @override
  Future<TourBooking> createBooking({
    required String tourScheduleId,
    required List<BookingParticipant> participants,
    required String idempotencyKey,
    String? contractAcceptanceToken,
    String? voucherCode,
    BookingPaymentPlan paymentPlan = BookingPaymentPlan.full,
  }) async {
    createdPlans.add(paymentPlan);
    return TourBooking(
      bookingId: '900',
      bookingCode: 'BK-DEP-900',
      status: 'PendingPayment',
      tourScheduleId: tourScheduleId,
      currency: 'VND',
      subtotalAmount: 1000000,
      discountAmount: 0,
      totalAmount: 1000000,
      paymentExpiresAt: DateTime.utc(2026, 12, 10, 10, 30),
      createdAt: DateTime.utc(2026, 12, 10, 10, 15),
      paymentPlan: paymentPlan,
      depositAmount: 300000,
      balanceAmount: 700000,
      amountDueNow: paymentPlan == BookingPaymentPlan.deposit
          ? 300000
          : 1000000,
      balanceDueAtUtc: DateTime.utc(2026, 12, 15, 0, 0),
    );
  }
}

final class _DepositFakePaymentRepository implements PaymentRepository {
  _DepositFakePaymentRepository({required this.hasPendingBalance});

  bool hasPendingBalance;
  int startCalls = 0;

  @override
  Future<PaymentLink> createOrReusePayment(String bookingId) async {
    startCalls++;
    return PaymentLink(
      paymentId: hasPendingBalance ? 202 : 201,
      bookingId: bookingId,
      orderCode: hasPendingBalance ? 20202 : 20101,
      amount: hasPendingBalance ? 700000 : 300000,
      currency: 'VND',
      checkoutUrl: 'https://pay.payos.vn/web/balance',
      expiresAt: DateTime.utc(2026, 12, 15, 0, 0),
      status: hasPendingBalance
          ? PaymentTransactionStatus.pending
          : PaymentTransactionStatus.success,
      installmentType: hasPendingBalance ? 'Balance' : 'Deposit',
      balanceDueAtUtc: DateTime.utc(2026, 12, 15, 0, 0),
    );
  }

  @override
  Future<BookingPaymentStatus> getBookingPaymentStatus(String bookingId) async {
    return BookingPaymentStatus(
      bookingId: bookingId,
      bookingCode: 'BK-DEP-900',
      bookingStatus: 'DepositPaid',
      paymentStatus: 'DepositPaid',
      paymentExpiresAt: DateTime.utc(2026, 12, 10, 10, 30),
      paymentPlan: 'Deposit',
      installmentType: hasPendingBalance ? 'Balance' : 'Deposit',
      depositAmount: 300000,
      balanceAmount: 700000,
      paidAmount: 300000,
      remainingAmount: 700000,
      balanceDueAtUtc: DateTime.utc(2026, 12, 15, 0, 0),
      canPayBalance: true,
      activePayment: ActivePaymentInfo(
        paymentId: hasPendingBalance ? 202 : 201,
        gateway: 'PayOS',
        orderCode: hasPendingBalance ? 20202 : 20101,
        amount: hasPendingBalance ? 700000 : 300000,
        currency: 'VND',
        checkoutUrl: 'https://pay.payos.vn/web/balance',
        expiresAt: DateTime.utc(2026, 12, 15, 0, 0),
        status: hasPendingBalance
            ? PaymentTransactionStatus.pending
            : PaymentTransactionStatus.success,
      ),
    );
  }

  @override
  Future<void> cancelPayment(String bookingId) async {}

  @override
  Future<PaymentTransactionStatus> completeMockPayment({
    required int paymentId,
    required String outcome,
  }) async => PaymentTransactionStatus.success;
}

void main() {
  group('ISSUE-251 Mobile Deposit & Balance', () {
    test(
      'parseBookingQuote and parseTourBooking parse deposit fields and keep defaults',
      () {
        final quote = parseBookingQuote({
          'tourId': '45',
          'tourScheduleId': '123',
          'currency': 'VND',
          'participantCounts': {'adult': 2, 'child': 0, 'infant': 0},
          'priceBreakdown': [
            {
              'participantType': 'Adult',
              'quantity': 2,
              'unitPrice': 1000000,
              'lineAmount': 2000000,
            },
          ],
          'subtotalAmount': 2000000,
          'discountAmount': 200000,
          'totalAmount': 1800000,
          'remainingSlots': 6,
          'allowDeposit': true,
          'depositEligible': true,
          'depositPercent': 30,
          'selectedPaymentPlan': 'Deposit',
          'depositAmount': 540000,
          'balanceAmount': 1260000,
          'amountDueNow': 540000,
          'balanceDueAtUtc': '2026-12-15T00:00:00Z',
          'balanceDueDaysBeforeDeparture': 5,
        });

        expect(quote.allowDeposit, isTrue);
        expect(quote.depositEligible, isTrue);
        expect(quote.depositPercent, 30);
        expect(quote.selectedPaymentPlan, BookingPaymentPlan.deposit);
        expect(quote.depositAmount, 540000);
        expect(quote.balanceAmount, 1260000);
        expect(quote.amountDueNow, 540000);
        expect(quote.balanceDueDaysBeforeDeparture, 5);

        final legacyBooking = parseTourBooking({
          'bookingId': '10',
          'bookingCode': 'BK-10',
          'status': 'PendingPayment',
          'tourScheduleId': '123',
          'currency': 'VND',
          'subtotalAmount': 1000000,
          'discountAmount': 0,
          'totalAmount': 1000000,
          'paymentExpiresAt': '2026-12-10T10:30:00Z',
          'createdAt': '2026-12-10T10:15:00Z',
        });
        expect(legacyBooking.paymentPlan, BookingPaymentPlan.full);
        expect(legacyBooking.amountDueNow, 1000000);
      },
    );

    test(
      'BookTourCubit toggles paymentPlan and falls back to full when ineligible',
      () async {
        final repo = _DepositFakeBookingRepository(depositEligible: true);
        final cubit = BookTourCubit(
          tourScheduleId: '123',
          quoteBooking: QuoteBookingUseCase(repo),
          createBooking: CreateBookingUseCase(repo),
          getBookingContact: GetBookingContactUseCase(repo),
          getBookingContractPdf: GetBookingContractPdfUseCase(repo),
        );

        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(cubit.state.effectivePaymentPlan, BookingPaymentPlan.full);

        cubit.selectPaymentPlan(BookingPaymentPlan.deposit);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(repo.quotedPlans.last, BookingPaymentPlan.deposit);
        expect(cubit.state.effectivePaymentPlan, BookingPaymentPlan.deposit);

        cubit.setAgreedToTerms(true);
        await cubit.submit();
        expect(repo.createdPlans.last, BookingPaymentPlan.deposit);

        repo.depositEligible = false;
        cubit.selectPaymentPlan(BookingPaymentPlan.full);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        cubit.selectPaymentPlan(BookingPaymentPlan.deposit);
        await Future<void>.delayed(const Duration(milliseconds: 400));
        expect(cubit.state.effectivePaymentPlan, BookingPaymentPlan.full);

        await cubit.close();
      },
    );

    test(
      'parsePaymentLink & parseBookingPaymentStatus handle DepositPaid accurately',
      () {
        final link = parsePaymentLink({
          'paymentId': 202,
          'bookingId': '900',
          'amount': 700000,
          'currency': 'VND',
          'checkoutUrl': 'https://pay.payos.vn/web/bal',
          'paymentLinkExpiresAtUtc': '2026-12-15T00:00:00Z',
          'status': 'Pending',
          'installmentType': 'Balance',
          'balanceDueAtUtc': '2026-12-15T00:00:00Z',
        });
        expect(link.installmentType, 'Balance');
        expect(link.balanceDueAtUtc, DateTime.utc(2026, 12, 15));

        final status = parseBookingPaymentStatus({
          'bookingId': '900',
          'bookingCode': 'BK-DEP-900',
          'bookingStatus': 'DepositPaid',
          'paymentStatus': 'DepositPaid',
          'bookingPaymentExpiresAtUtc': '2026-12-10T10:30:00Z',
          'paymentPlan': 'Deposit',
          'depositAmount': 300000,
          'balanceAmount': 700000,
          'paidAmount': 300000,
          'remainingAmount': 700000,
          'balanceDueAtUtc': '2026-12-15T00:00:00Z',
          'canPayBalance': true,
        });
        expect(status.isDepositPaid, isTrue);
        expect(status.isPaid, isFalse);
        expect(status.canPayBalance, isTrue);
        expect(status.remainingAmount, 700000);
      },
    );

    testWidgets(
      'PaymentPage shows DepositPaidView when deposit settled without pending balance checkout',
      (tester) async {
        final repo = _DepositFakePaymentRepository(hasPendingBalance: false);
        final cubit = PaymentCubit(
          createOrReusePayment: CreateOrReusePaymentUseCase(repo),
          getBookingPaymentStatus: GetBookingPaymentStatusUseCase(repo),
          completeMockPayment: CompleteMockPaymentUseCase(repo),
          cancelPayment: CancelPaymentUseCase(repo),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: BlocProvider.value(
              value: cubit,
              child: const PaymentPage(bookingId: '900'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Đặt Cọc Thành Công!'), findsOneWidget);
        expect(
          find.byKey(const Key('payment-pay-balance-button')),
          findsOneWidget,
        );

        await cubit.close();
      },
    );

    testWidgets(
      'PaymentPage shows active balance checkout when balance link is pending',
      (tester) async {
        final repo = _DepositFakePaymentRepository(hasPendingBalance: true);
        final cubit = PaymentCubit(
          createOrReusePayment: CreateOrReusePaymentUseCase(repo),
          getBookingPaymentStatus: GetBookingPaymentStatusUseCase(repo),
          completeMockPayment: CompleteMockPaymentUseCase(repo),
          cancelPayment: CancelPaymentUseCase(repo),
        );

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light,
            home: BlocProvider.value(
              value: cubit,
              child: const PaymentPage(bookingId: '900'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Đặt Cọc Thành Công!'), findsNothing);
        expect(find.text('Chờ tất toán'), findsOneWidget);

        await cubit.close();
      },
    );

    test(
      'TripRecordsJson parses additive deposit fields and canPayBalance',
      () {
        final page = TripRecordsJson.page({
          'page': 1,
          'pageSize': 20,
          'totalCount': 1,
          'items': [
            {
              'kind': 'commerceBooking',
              'tripType': 'TourBooking',
              'id': 900,
              'tab': 'Upcoming',
              'title': 'Tour Đặt Cọc',
              'departureAtUtc': '2026-12-20T01:00:00Z',
              'status': 'DepositPaid',
              'bookingCode': 'BK-DEP-900',
              'participantCount': 2,
              'totalAmount': 1000000,
              'paymentPlan': 'Deposit',
              'paymentStatus': 'DepositPaid',
              'depositAmount': 300000,
              'balanceAmount': 700000,
              'paidAmount': 300000,
              'remainingAmount': 700000,
              'balanceDueAtUtc': '2026-12-15T00:00:00Z',
              'actions': {
                'canReview': false,
                'canViewETicket': false,
                'ticketId': null,
                'canViewRefund': false,
                'canPayBalance': true,
              },
              'reviewableRecord': {'kind': 'commerceBooking', 'id': 900},
              'review': {'exists': false},
            },
          ],
        });

        final booking = page.items.single as BookingTripRecord;
        expect(booking.actions.canPayBalance, isTrue);
        expect(booking.remainingAmount, 700000);
        expect(booking.paymentPlan, 'Deposit');
      },
    );

    testWidgets(
      'TripHistoryCard renders DepositPaid and DepositForfeited states',
      (tester) async {
        BookingTripRecord? paidBalanceFor;
        final depositRecord = BookingTripRecord(
          id: 900,
          tab: TripStatus.upcoming,
          title: 'Tour Đặt Cọc Đà Nẵng',
          departureAtUtc: DateTime.utc(2026, 12, 20),
          status: 'DepositPaid',
          actions: const TripRecordActions(
            canReview: false,
            canViewETicket: false,
            ticketId: null,
            canViewRefund: false,
            canPayBalance: true,
          ),
          bookingCode: 'BK-DEP-900',
          participantCount: 2,
          totalAmount: 1000000,
          paymentPlan: 'Deposit',
          paymentStatus: 'DepositPaid',
          depositAmount: 300000,
          balanceAmount: 700000,
          paidAmount: 300000,
          remainingAmount: 700000,
          balanceDueAtUtc: DateTime.utc(2026, 12, 15),
          reviewableRecord: const ReviewableRecordRef(
            kind: ReviewableRecordKind.commerceBooking,
            id: 900,
          ),
          review: const TripRecordReview(exists: false),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripHistoryCard(
                record: depositRecord,
                onViewEticket: (_) {},
                onWriteReview: (_) {},
                onViewReview: (_) {},
                onViewRefund: (_) {},
                onViewDetails: (_) {},
                onPayBalance: (r) => paidBalanceFor = r,
              ),
            ),
          ),
        );

        expect(find.text('Đã đặt cọc · Chờ tất toán'), findsOneWidget);
        expect(find.byKey(const Key('trip-pay-balance')), findsOneWidget);
        await tester.tap(find.byKey(const Key('trip-pay-balance')));
        expect(paidBalanceFor?.id, 900);

        final forfeitedRecord = BookingTripRecord(
          id: 901,
          tab: TripStatus.cancelled,
          title: 'Tour Quá Hạn',
          departureAtUtc: DateTime.utc(2026, 12, 20),
          status: 'Cancelled',
          actions: const TripRecordActions(
            canReview: false,
            canViewETicket: false,
            ticketId: null,
            canViewRefund: false,
          ),
          bookingCode: 'BK-FORF-901',
          participantCount: 1,
          totalAmount: 1000000,
          paymentPlan: 'Deposit',
          paymentStatus: 'DepositForfeited',
          reviewableRecord: const ReviewableRecordRef(
            kind: ReviewableRecordKind.commerceBooking,
            id: 901,
          ),
          review: const TripRecordReview(exists: false),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TripHistoryCard(
                record: forfeitedRecord,
                onViewEticket: (_) {},
                onWriteReview: (_) {},
                onViewReview: (_) {},
                onViewRefund: (_) {},
                onViewDetails: (_) {},
              ),
            ),
          ),
        );

        expect(find.text('Đã hủy · Quá hạn tất toán'), findsOneWidget);
      },
    );
  });
}
