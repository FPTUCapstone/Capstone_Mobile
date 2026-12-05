import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/core/error/failures.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/domain/entities/partial_refund_proposal.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/cubit/partial_refund_proposal_cubit.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/presentation/pages/partial_refund_proposal_page.dart';
import 'package:trip_mate_mobile/features/partial_refund_proposal/resources/partial_refund_proposal_en.dart';

import 'partial_refund_proposal_fakes.dart';

void main() {
  late FakePartialRefundProposalRepository repository;

  setUp(() => repository = FakePartialRefundProposalRepository());

  Future<PartialRefundProposalCubit> pumpPage(WidgetTester tester) async {
    final cubit = buildCubit(repository);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const PartialRefundProposalPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return cubit;
  }

  testWidgets(
    'Round 1 shows proposed amount, refundable cap, percent badge, stepper, reason, deadline, Accept and Counter-Offer',
    (tester) async {
      repository.reads.add(openProposal(round: 1));

      await pumpPage(tester);

      expect(find.text('BK-UC75'), findsOneWidget);
      expect(find.text('500,000 VND'), findsOneWidget);
      expect(find.textContaining('1,000,000 VND'), findsOneWidget);
      expect(
        find.text(PartialRefundProposalStrings.maxPercentBadge(50)),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.roundBadge(1)),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.stepRound1),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.stepRound2),
        findsOneWidget,
      );
      expect(find.text('Partial refund for skipped stop'), findsOneWidget);
      // 03:00 UTC is 10:00 in Asia/Ho_Chi_Minh.
      expect(find.text('09/11/2026 10:00'), findsOneWidget);
      expect(find.text(PartialRefundProposalStrings.accept), findsOneWidget);
      expect(
        find.text(PartialRefundProposalStrings.counterOffer),
        findsOneWidget,
      );
      expect(find.byKey(const Key('partial_refund_decline')), findsNothing);
    },
  );

  testWidgets('accepting asks for confirmation, then shows MSG164', (
    tester,
  ) async {
    repository
      ..reads.add(openProposal())
      ..responses.add(recorded(PartialRefundDecision.accept));
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('partial_refund_accept')));
    await tester.pumpAndSettle();
    expect(find.text(PartialRefundProposalStrings.acceptTitle), findsOneWidget);
    expect(repository.calls, ['get:501']);

    await tester.tap(find.byKey(const Key('partial_refund_confirm')));
    await tester.pumpAndSettle();

    expect(repository.calls.last, 'respond:501:Accept');
    expect(find.text(PartialRefundProposalStrings.recorded), findsOneWidget);
    expect(
      find.text(PartialRefundProposalStrings.statusApproved.toUpperCase()),
      findsOneWidget,
    );
    expect(find.byKey(const Key('partial_refund_accept')), findsNothing);
    expect(
      find.text(PartialRefundProposalStrings.responseClosed),
      findsNothing,
    );
  });

  testWidgets(
    'Round 1 Counter-Offer preset chip fills amount and submits Counter-Offer',
    (tester) async {
      repository
        ..reads.add(openProposal(round: 1, refundableAmount: 1000000))
        ..responses.add(
          recorded(
            PartialRefundDecision.counterOffer,
            counterOfferAmount: 750000,
          ),
        );
      await pumpPage(tester);

      await tester.tap(find.byKey(const Key('partial_refund_counter_offer')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('partial_refund_preset_75')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('partial_refund_reason_input')),
        'Missed two stops',
      );
      await tester.tap(find.byKey(const Key('partial_refund_confirm')));
      await tester.pumpAndSettle();

      expect(repository.calls.last, 'respond:501:CounterOffer');
      expect(repository.responseInputs.last.requestedAmount, 750000);
      expect(repository.responseInputs.last.reason, 'Missed two stops');
      expect(find.text(PartialRefundProposalStrings.recorded), findsOneWidget);
      expect(
        find.text(
          PartialRefundProposalStrings.statusAwaitingReconsideration
              .toUpperCase(),
        ),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.responseClosed),
        findsNothing,
      );
    },
  );

  testWidgets(
    'Round 2 final Decline requires reason and transitions to AwaitingStaffReview',
    (tester) async {
      repository
        ..reads.add(openProposal(round: 2))
        ..responses.add(recorded(PartialRefundDecision.decline));
      await pumpPage(tester);

      expect(
        find.text(
          PartialRefundProposalStrings.statusAwaitingTravelerFinal
              .toUpperCase(),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('partial_refund_counter_offer')),
        findsNothing,
      );
      await tester.tap(find.byKey(const Key('partial_refund_decline')));
      await tester.pumpAndSettle();
      expect(
        find.text(PartialRefundProposalStrings.declineTitle),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const Key('partial_refund_reason_input')),
        'Still unacceptable',
      );
      await tester.tap(find.byKey(const Key('partial_refund_confirm')));
      await tester.pumpAndSettle();

      expect(repository.calls.last, 'respond:501:Decline');
      expect(repository.responseInputs.last.reason, 'Still unacceptable');
      expect(
        find.text(
          PartialRefundProposalStrings.statusAwaitingStaffReview.toUpperCase(),
        ),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.responseClosed),
        findsNothing,
      );
    },
  );

  testWidgets('cancelling the confirmation sends nothing', (tester) async {
    repository.reads.add(openProposal(round: 2));
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('partial_refund_decline')));
    await tester.pumpAndSettle();
    expect(
      find.text(PartialRefundProposalStrings.declineTitle),
      findsOneWidget,
    );
    await tester.tap(find.text(PartialRefundProposalStrings.cancel));
    await tester.pumpAndSettle();

    expect(repository.calls, ['get:501']);
    expect(find.byKey(const Key('partial_refund_decline')), findsOneWidget);
  });

  testWidgets(
    'active non-answerable states hide buttons without showing MSG165',
    (tester) async {
      repository.reads.add(
        openProposal(
          status: PartialRefundProposalStatus.awaitingStaffEvidence,
          canRespond: false,
        ),
      );

      await pumpPage(tester);

      expect(
        find.text(
          PartialRefundProposalStrings.statusAwaitingStaffEvidence
              .toUpperCase(),
        ),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.responseClosed),
        findsNothing,
      );
      expect(find.byKey(const Key('partial_refund_accept')), findsNothing);
      expect(find.byKey(const Key('partial_refund_decline')), findsNothing);
      expect(
        find.byKey(const Key('partial_refund_counter_offer')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'overdue proposal shows overdue status and MSG165 without action buttons',
    (tester) async {
      repository.reads.add(
        openProposal(
          status: PartialRefundProposalStatus.awaitingTravelerResponse,
          canRespond: false,
        ),
      );

      await pumpPage(tester);

      expect(
        find.text(PartialRefundProposalStrings.statusOverdue.toUpperCase()),
        findsOneWidget,
      );
      expect(
        find.text(PartialRefundProposalStrings.responseClosed),
        findsOneWidget,
      );
      expect(find.byKey(const Key('partial_refund_accept')), findsNothing);
      expect(find.byKey(const Key('partial_refund_decline')), findsNothing);
      expect(
        find.byKey(const Key('partial_refund_counter_offer')),
        findsNothing,
      );
    },
  );

  testWidgets('expired proposal shows expired status and MSG165', (
    tester,
  ) async {
    repository.reads.add(
      openProposal(
        status: PartialRefundProposalStatus.expired,
        canRespond: false,
      ),
    );

    await pumpPage(tester);

    expect(
      find.text(PartialRefundProposalStrings.statusExpired.toUpperCase()),
      findsOneWidget,
    );
    expect(
      find.text(PartialRefundProposalStrings.responseClosed),
      findsOneWidget,
    );
    expect(find.byKey(const Key('partial_refund_accept')), findsNothing);
  });

  testWidgets('a failed send shows MSG127 and keeps the buttons', (
    tester,
  ) async {
    repository
      ..reads.add(openProposal(round: 2))
      ..responses.add(const NetworkFailure());
    await pumpPage(tester);

    await tester.tap(find.byKey(const Key('partial_refund_decline')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('partial_refund_reason_input')),
      'Network test',
    );
    await tester.tap(find.byKey(const Key('partial_refund_confirm')));
    await tester.pumpAndSettle();

    expect(find.text(PartialRefundProposalStrings.systemError), findsOneWidget);
    expect(find.byKey(const Key('partial_refund_decline')), findsOneWidget);
  });

  testWidgets('access to another traveler booking shows MSG126', (
    tester,
  ) async {
    repository.reads.add(const PermissionFailure());

    await pumpPage(tester);

    expect(
      find.text(PartialRefundProposalStrings.accessDenied),
      findsOneWidget,
    );
    expect(find.text(PartialRefundProposalStrings.retry), findsNothing);
  });
}
