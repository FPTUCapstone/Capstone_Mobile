import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_participant.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/booking_quote.dart';
import 'package:trip_mate_mobile/features/booking/domain/entities/participant_type.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/create_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contact_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/get_booking_contract_pdf_use_case.dart';
import 'package:trip_mate_mobile/features/booking/domain/usecases/quote_booking_use_case.dart';
import 'package:trip_mate_mobile/features/booking/presentation/cubit/book_tour_cubit.dart';
import 'package:trip_mate_mobile/features/booking/presentation/cubit/book_tour_state.dart';

import '../../booking_fakes.dart';

BookTourCubit _cubit(
  FakeBookingRepository repository, {
  int? initialAdultCount,
}) => BookTourCubit(
  tourScheduleId: '123',
  initialAdultCount: initialAdultCount,
  quoteBooking: QuoteBookingUseCase(repository),
  createBooking: CreateBookingUseCase(repository),
  getBookingContact: GetBookingContactUseCase(repository),
  getBookingContractPdf: GetBookingContractPdfUseCase(repository),
);

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 400));

void main() {
  test(
    'requires the current contract acceptance before creating a booking',
    () async {
      final repository = FakeBookingRepository()
        ..contract = const BookingContract(
          versionId: '2',
          acceptanceToken: 'first',
        );
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await _settle();
      cubit.setAgreedToTerms(true);
      await cubit.submit();
      expect(repository.createCalls, isEmpty);

      cubit.setContractAccepted('first', true);
      repository.contract = const BookingContract(
        versionId: '3',
        acceptanceToken: 'second',
      );
      cubit.applyVoucherCode('NEW');
      await _settle();
      await cubit.submit();
      expect(repository.createCalls, isEmpty);

      cubit.setContractAccepted('second', true);
      await cubit.submit();
      expect(repository.createTokens, ['second']);
    },
  );
  test('invalid lead contact never reaches create booking', () async {
    final repository = FakeBookingRepository();
    final cubit = _cubit(repository);
    addTearDown(cubit.close);
    await _settle();
    cubit.setAgreedToTerms(true);
    for (final phone in [
      '',
      '091234567',
      '09123456789',
      '1912345678',
      '091 2345678',
    ]) {
      cubit.updateLeadPhone(phone);
      await cubit.submit();
      expect(repository.createCalls, isEmpty, reason: phone);
    }
    cubit.updateLeadPhone('0912345678');
    for (final name in ['', ' ' * 3, 'A' * 101]) {
      cubit.updateLeadFullName(name);
      await cubit.submit();
      expect(repository.createCalls, isEmpty, reason: name);
    }
    cubit.updateLeadFullName('Nguyen Van A');
    for (final email in ['invalid', 'a@', 'a b@example.com']) {
      cubit.updateLeadEmail(email);
      await cubit.submit();
      expect(repository.createCalls, isEmpty, reason: email);
    }
    cubit.updateLeadEmail(' traveler@example.com ');
    expect(cubit.state.canSubmit, isTrue);
    cubit.updateLeadEmail('');
    expect(cubit.state.canSubmit, isTrue);
  });
  test('preserves mixed participants in the first quote', () async {
    final repository = FakeBookingRepository();
    final cubit = BookTourCubit(
      tourScheduleId: '123',
      initialParticipantCounts: const ParticipantCounts(
        adult: 2,
        child: 1,
        infant: 1,
      ),
      quoteBooking: QuoteBookingUseCase(repository),
      createBooking: CreateBookingUseCase(repository),
      getBookingContact: GetBookingContactUseCase(repository),
      getBookingContractPdf: GetBookingContractPdfUseCase(repository),
    );
    addTearDown(cubit.close);
    await _settle();
    expect(
      repository.quoteCalls.single.$2,
      const ParticipantCounts(adult: 2, child: 1, infant: 1),
    );
  });
  group('lead contact prefill', () {
    test(
      'loads profile contact values without making them immutable',
      () async {
        final repository = FakeBookingRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);

        await _settle();

        expect(cubit.state.leadFullName, 'Nguyen Van A');
        expect(cubit.state.leadPhone, '0912345678');
        expect(cubit.state.leadEmail, 'traveler@example.com');

        cubit.updateLeadPhone('');
        expect(cubit.state.leadPhone, isEmpty);
      },
    );

    test('keeps the form usable when profile lookup fails', () async {
      final repository = FakeBookingRepository(failContactLookup: true);
      final cubit = _cubit(repository);
      addTearDown(cubit.close);

      await _settle();

      expect(cubit.state.leadFullName, isEmpty);
      expect(cubit.state.leadPhone, isEmpty);
      expect(cubit.state.quoteStatus, QuoteStatus.ready);
    });
  });

  group('quote', () {
    test('uses a valid initial adult count for the first quote', () async {
      final repository = FakeBookingRepository();
      final cubit = _cubit(repository, initialAdultCount: 4);
      addTearDown(cubit.close);

      await _settle();

      expect(cubit.state.participantCounts, const ParticipantCounts(adult: 4));
      expect(
        repository.quoteCalls.single.$2,
        const ParticipantCounts(adult: 4),
      );
      expect(repository.createCalls, isEmpty);
    });

    test(
      'uses the default adult count for an out-of-range initial value',
      () async {
        for (final initialAdultCount in [0, -1, 51]) {
          final repository = FakeBookingRepository();
          final cubit = _cubit(
            repository,
            initialAdultCount: initialAdultCount,
          );
          addTearDown(cubit.close);

          await _settle();

          expect(
            cubit.state.participantCounts,
            const ParticipantCounts(adult: 1),
          );
          expect(
            repository.quoteCalls.single.$2,
            const ParticipantCounts(adult: 1),
          );
        }
      },
    );

    test(
      'requests a quote for the initial participant counts on construction',
      () async {
        final repository = FakeBookingRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);

        await _settle();

        expect(repository.quoteCalls, hasLength(1));
        expect(cubit.state.quoteStatus, QuoteStatus.ready);
        expect(cubit.state.quote, isNotNull);
      },
    );

    test(
      'debounces repeated count changes into a single quote request',
      () async {
        final repository = FakeBookingRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await _settle();
        final callsBeforeChange = repository.quoteCalls.length;

        cubit.updateParticipantCounts(
          const ParticipantCounts(adult: 1, child: 1),
        );
        cubit.updateParticipantCounts(
          const ParticipantCounts(adult: 1, child: 2),
        );
        cubit.updateParticipantCounts(
          const ParticipantCounts(adult: 1, child: 3),
        );
        await _settle();

        expect(repository.quoteCalls.length, callsBeforeChange + 1);
        expect(
          repository.quoteCalls.last.$2,
          const ParticipantCounts(adult: 1, child: 3),
        );
      },
    );

    test('a quote failure is reported without crashing the cubit', () async {
      final repository = FakeBookingRepository(failQuotes: 1);
      final cubit = _cubit(repository);
      addTearDown(cubit.close);

      await _settle();

      expect(cubit.state.quoteStatus, QuoteStatus.failure);
      expect(cubit.state.quote, isNull);
    });

    test(
      'an applied voucher code is sent with the next quote request',
      () async {
        final repository = FakeBookingRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await _settle();

        cubit.applyVoucherCode('summer2026');
        await _settle();

        expect(repository.quoteCalls.last.$3, 'SUMMER2026');
        expect(cubit.state.voucherCode, 'SUMMER2026');
      },
    );
  });

  group('submit', () {
    test('cannot submit until terms are agreed and the phone is set', () async {
      final repository = FakeBookingRepository();
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await _settle();

      expect(cubit.state.canSubmit, isFalse);

      cubit.updateLeadFullName('Nguyen Van A');
      cubit.updateLeadPhone('0912345678');
      cubit.setAgreedToTerms(true);

      expect(cubit.state.canSubmit, isTrue);
    });

    test('a successful submit creates the booking and reports it', () async {
      final repository = FakeBookingRepository();
      final cubit = _cubit(repository);
      addTearDown(cubit.close);
      await _settle();
      cubit.updateLeadFullName('Nguyen Van A');
      cubit.updateLeadPhone('0912345678');
      cubit.setAgreedToTerms(true);

      await cubit.submit();

      expect(cubit.state.submitStatus, SubmitStatus.success);
      expect(cubit.state.createdBooking?.bookingCode, 'BK-20261017-00001');
      final participants = repository.createCalls.single.$2;
      expect(participants.single.fullName, 'Nguyen Van A');
      expect(participants.single.participantType, ParticipantType.adult);
    });

    test(
      'retrying the same submission reuses the idempotency key; an edit rotates it',
      () async {
        final repository = FakeBookingRepository(failCreates: 1);
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await _settle();
        cubit.updateLeadFullName('Nguyen Van A');
        cubit.updateLeadPhone('0912345678');
        cubit.setAgreedToTerms(true);

        await cubit.submit();
        expect(cubit.state.submitStatus, SubmitStatus.failure);
        await cubit.submit();
        expect(cubit.state.submitStatus, SubmitStatus.success);
        expect(repository.createKeys[1], repository.createKeys[0]);

        cubit.updateLeadFullName('Edited Name');
        await cubit.submit();
        expect(repository.createKeys[2], isNot(repository.createKeys[1]));
      },
    );

    test(
      'does not build a participant list for a stale quote under capacity',
      () async {
        final repository = FakeBookingRepository();
        final cubit = _cubit(repository);
        addTearDown(cubit.close);
        await _settle();
        cubit.updateLeadFullName('Nguyen Van A');
        cubit.updateLeadPhone('0912345678');
        cubit.setAgreedToTerms(true);

        // Changing counts invalidates the previous quote until a fresh one resolves.
        cubit.updateParticipantCounts(const ParticipantCounts(adult: 2));
        expect(cubit.state.canSubmit, isFalse);
      },
    );

    test(
      'allows empty phone for child and infant while validating non-empty child phone and companion adult phone',
      () async {
        final repository = FakeBookingRepository();
        final cubit = BookTourCubit(
          tourScheduleId: '123',
          initialParticipantCounts: const ParticipantCounts(
            adult: 2,
            child: 1,
            infant: 1,
          ),
          quoteBooking: QuoteBookingUseCase(repository),
          createBooking: CreateBookingUseCase(repository),
          getBookingContact: GetBookingContactUseCase(repository),
          getBookingContractPdf: GetBookingContractPdfUseCase(repository),
        );
        addTearDown(cubit.close);
        await _settle();

        cubit.updateLeadFullName('Nguyen Van A');
        cubit.updateLeadPhone('0912345678');
        cubit.setAgreedToTerms(true);

        cubit.updateParticipantField(
          'adult-2',
          fullName: 'Nguoi Lon 2',
          dateOfBirth: '01/01/1995',
        );
        cubit.updateParticipantField(
          'child-1',
          fullName: 'Be An',
          phoneNumber: '123',
          dateOfBirth: '10/05/2018',
        );
        cubit.updateParticipantField(
          'infant-1',
          fullName: 'Be Bo',
          dateOfBirth: '01/02/2024',
        );

        final invalidErrors = cubit.validateParticipants();
        expect(invalidErrors['adult-2:phoneNumber'], isNotNull);
        expect(invalidErrors['child-1:phoneNumber'], isNotNull);
        expect(invalidErrors.containsKey('infant-1:phoneNumber'), isFalse);

        cubit.updateParticipantField('adult-2', phoneNumber: '0987654321');
        cubit.updateParticipantField('child-1', phoneNumber: '');

        expect(cubit.validateParticipants(), isEmpty);

        await cubit.submit();
        expect(cubit.state.submitStatus, SubmitStatus.success);
        final participants = repository.createCalls.single.$2;
        expect(participants[1].phoneNumber, '0987654321');
        expect(participants[2].phoneNumber, isNull);
        expect(participants[3].phoneNumber, isNull);
        expect(participants[2].toJson().containsKey('phoneNumber'), isFalse);
        expect(participants[3].toJson().containsKey('phoneNumber'), isFalse);
      },
    );
  });
}
