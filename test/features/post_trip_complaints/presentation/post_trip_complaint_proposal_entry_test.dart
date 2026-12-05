import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/entities/post_trip_complaint.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/repositories/post_trip_complaint_repository.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/domain/usecases/post_trip_complaint_use_cases.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/my_post_trip_complaints_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/cubit/post_trip_complaint_cubit.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/pages/my_post_trip_complaints_page.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/presentation/pages/post_trip_complaint_page.dart';
import 'package:trip_mate_mobile/features/post_trip_complaints/resources/post_trip_complaint_strings.dart';

final class _FakeRepo implements PostTripComplaintRepository {
  _FakeRepo({this.items = const [], this.context});

  final List<MyPostTripComplaint> items;
  final PostTripComplaintContext? context;
  int listLoads = 0;
  int contextLoads = 0;

  @override
  Future<List<MyPostTripComplaint>> listMine() async {
    listLoads += 1;
    return items;
  }

  @override
  Future<PostTripComplaintContext> getContext(int bookingId) async {
    contextLoads += 1;
    return context!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

MyPostTripComplaint _item({
  required int complaintId,
  required int bookingId,
  required String code,
  required String status,
}) => MyPostTripComplaint(
  complaintId: complaintId,
  bookingId: bookingId,
  bookingCode: code,
  tourTitle: 'Tour Đà Nẵng - Bà Nà Hills 1N',
  status: status,
  reasonCategory: PostTripComplaintReasonCategory.serviceQuality,
  submittedAtUtc: DateTime.utc(2026, 11, 20),
  responseDeadlineUtc: DateTime.utc(2026, 11, 23),
  evidenceCount: 0,
);

PostTripComplaintContext _detailContext(String status) =>
    PostTripComplaintContext(
      bookingId: 301,
      bookingCode: 'UC75R1COUNT',
      tourTitle: 'Tour Đà Nẵng - Bà Nà Hills 1N',
      endAtUtc: DateTime.utc(2026, 11, 18),
      submissionDeadlineUtc: DateTime.utc(2026, 11, 21),
      canSubmit: false,
      canAmendEvidence: false,
      complaint: ExistingPostTripComplaint(
        id: 501,
        status: status,
        reasonCategory: PostTripComplaintReasonCategory.serviceQuality,
        reasonDetail: 'Bỏ điểm dừng chân theo lịch trình.',
        submittedAtUtc: DateTime.utc(2026, 11, 19),
        responseDeadlineUtc: DateTime.utc(2026, 11, 22),
        evidence: const [],
      ),
    );

void main() {
  testWidgets(
    'MyPostTripComplaintsPage shows primary/secondary proposal buttons, hides for new complaint, and pushes Screen #97',
    (tester) async {
      final repo = _FakeRepo(
        items: [
          _item(
            complaintId: 501,
            bookingId: 301,
            code: 'UC75-WAIT',
            status: 'AwaitingTravelerResponse',
          ),
          _item(
            complaintId: 502,
            bookingId: 302,
            code: 'UC75-OK',
            status: 'Approved',
          ),
          _item(
            complaintId: 503,
            bookingId: 303,
            code: 'UC75-NEW',
            status: 'AwaitingOperatorResponse',
          ),
        ],
      );
      final cubit = MyPostTripComplaintsCubit(ListMyPostTripComplaints(repo));
      addTearDown(cubit.close);
      await cubit.load();

      String? openedProposalId;
      final router = GoRouter(
        initialLocation: AppRoutes.myPostTripComplaints,
        routes: [
          GoRoute(
            path: AppRoutes.myPostTripComplaints,
            builder: (_, _) => BlocProvider.value(
              value: cubit,
              child: const MyPostTripComplaintsPage(),
            ),
          ),
          GoRoute(
            path: AppRoutes.partialRefundProposalPattern,
            builder: (_, state) {
              openedProposalId = state.pathParameters['complaintId'];
              return Scaffold(body: Text('SCREEN97:$openedProposalId'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('CHỜ PHẢN HỒI CỦA BẠN'), findsOneWidget);
      expect(find.text('ĐÃ DUYỆT HOÀN TIỀN'), findsOneWidget);
      expect(find.text('CHỜ ĐƠN VỊ ĐIỀU HÀNH PHẢN HỒI'), findsOneWidget);

      expect(
        find.byKey(const Key('complaint_proposal_entry_501')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('complaint_proposal_entry_502')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('complaint_proposal_entry_503')),
        findsNothing,
      );

      await tester.tap(find.byKey(const Key('complaint_proposal_entry_501')));
      await tester.pumpAndSettle();

      expect(openedProposalId, '501');
      expect(find.text('SCREEN97:501'), findsOneWidget);
    },
  );

  testWidgets(
    'PostTripComplaintPage shows proposal callout for AwaitingTravelerResponse and pushes Screen #97',
    (tester) async {
      final repo = _FakeRepo(
        context: _detailContext('AwaitingTravelerResponse'),
      );
      final cubit = PostTripComplaintCubit(
        bookingId: 301,
        getContext: GetPostTripComplaintContext(repo),
        submit: SubmitPostTripComplaint(repo),
        amend: AmendPostTripComplaintEvidence(repo),
        download: DownloadPostTripComplaintEvidence(repo),
      );
      addTearDown(cubit.close);
      await cubit.load();

      String? openedProposalId;
      final router = GoRouter(
        initialLocation: AppRoutes.postTripComplaint(301),
        routes: [
          GoRoute(
            path: AppRoutes.postTripComplaintPattern,
            builder: (_, _) => BlocProvider.value(
              value: cubit,
              child: const PostTripComplaintPage(),
            ),
          ),
          GoRoute(
            path: AppRoutes.partialRefundProposalPattern,
            builder: (_, state) {
              openedProposalId = state.pathParameters['complaintId'];
              return Scaffold(body: Text('SCREEN97:$openedProposalId'));
            },
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(
        find.text(PostTripComplaintStrings.proposalCalloutTitle),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('complaint_detail_proposal_entry')),
        findsOneWidget,
      );

      await tester.ensureVisible(
        find.byKey(const Key('complaint_detail_proposal_entry')),
      );
      await tester.tap(
        find.byKey(const Key('complaint_detail_proposal_entry')),
      );
      await tester.pumpAndSettle();

      expect(openedProposalId, '501');
      expect(find.text('SCREEN97:501'), findsOneWidget);
    },
  );

  testWidgets(
    'PostTripComplaintPage hides proposal callout for AwaitingOperatorResponse',
    (tester) async {
      final repo = _FakeRepo(
        context: _detailContext('AwaitingOperatorResponse'),
      );
      final cubit = PostTripComplaintCubit(
        bookingId: 301,
        getContext: GetPostTripComplaintContext(repo),
        submit: SubmitPostTripComplaint(repo),
        amend: AmendPostTripComplaintEvidence(repo),
        download: DownloadPostTripComplaintEvidence(repo),
      );
      addTearDown(cubit.close);
      await cubit.load();

      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const PostTripComplaintPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('complaint_detail_proposal_entry')),
        findsNothing,
      );
    },
  );
}
