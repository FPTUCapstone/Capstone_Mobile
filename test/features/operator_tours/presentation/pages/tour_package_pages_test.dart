import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_detail.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/entities/tour_package_draft.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/create_tour_package_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/load_tour_package_options_use_case.dart';
import 'package:trip_mate_mobile/features/operator_tours/domain/usecases/tour_package_use_cases.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/create_tour_package_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/cubit/operator_tours_cubit.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/pages/create_tour_package_page.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/pages/edit_tour_package_page.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/pages/operator_tours_page.dart';
import 'package:trip_mate_mobile/features/operator_tours/presentation/widgets/tour_package_widgets.dart';

import '../../operator_tours_fakes.dart';

Future<CreateTourPackageCubit> _loadedCubit(
  FakeOperatorTourRepository repository, {
  bool previewWarnings = false,
}) async {
  final cubit = CreateTourPackageCubit(
    createTour: CreateTourPackageUseCase(repository),
    loadOptions: LoadTourPackageOptionsUseCase(repository),
    getTour: GetTourPackageUseCase(repository),
    updateTour: UpdateTourPackageUseCase(repository),
    pendingChanges: ManagePendingTourChangeUseCase(repository),
    deleteTour: DeleteTourPackageUseCase(repository),
    addDeparture: AddTourDepartureUseCase(repository),
    submitForReview: SubmitTourForReviewUseCase(repository),
    media: ManageTourMediaUseCase(repository),
    evaluateWarnings: previewWarnings
        ? EvaluateTourItineraryWarningsUseCase(repository)
        : null,
  );
  await cubit.loadOptions();
  await cubit.loadDetail(42);
  return cubit;
}

Future<void> _pumpEditor(
  WidgetTester tester,
  CreateTourPackageCubit cubit,
) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // The editor pops itself after a successful submission, so it needs a real route stack.
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: Text('list')),
      ),
      GoRoute(
        path: '/edit',
        builder: (_, _) => BlocProvider.value(
          value: cubit,
          child: CreateTourPackagePage(initial: cubit.state.detail),
        ),
      ),
    ],
  );
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  unawaited(router.push<Object?>('/edit'));
  await tester.pumpAndSettle();
}

void main() {
  group('editor', () {
    testWidgets(
      'saving a focused stop editor survives the dialog exit animation',
      (tester) async {
        final cubit = await _loadedCubit(FakeOperatorTourRepository());
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);
        await tester.tap(find.text('Lịch trình (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Địa điểm #11'));
        await tester.pumpAndSettle();
        final fields = find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.at(1), '09:15');
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.textContaining('09:15'), findsWidgets);
      },
    );

    testWidgets('confirmation identifies tour and cancelling sends nothing', (
      tester,
    ) async {
      final repo = FakeOperatorTourRepository();
      final cubit = await _loadedCubit(repo);
      addTearDown(cubit.close);
      await _pumpEditor(tester, cubit);
      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gửi phê duyệt'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, 'Ghi chú gửi duyệt (tùy chọn)'),
        findsOneWidget,
      );
      expect(find.textContaining('nhân viên'), findsWidgets);
      await tester.tap(find.widgetWithText(TextButton, 'Hủy').last);
      await tester.pumpAndSettle();
      expect(repo.updates, isEmpty);
      expect(repo.submitted, isEmpty);
    });
    testWidgets('prefills an existing draft and offers save and submit', (
      tester,
    ) async {
      final cubit = await _loadedCubit(FakeOperatorTourRepository());
      addTearDown(cubit.close);

      await _pumpEditor(tester, cubit);

      expect(find.text('Chỉnh sửa gói tour'), findsOneWidget);
      expect(
        find.widgetWithText(TextFormField, 'Da Nang day tour'),
        findsOneWidget,
      );
      expect(find.text('Lịch trình (1)'), findsOneWidget);
      expect(find.text('Lịch khởi hành (1)'), findsOneWidget);
      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Lưu bản nháp'), findsOneWidget);
      expect(find.text('Gửi phê duyệt'), findsOneWidget);
      expect(find.textContaining('Thêm ảnh bìa'), findsOneWidget);
      expect(find.textContaining('đã xuất hiện trước đó'), findsOneWidget);
      expect(find.textContaining('Cable car'), findsWidgets);
    });

    testWidgets('a package awaiting review is shown but cannot be changed', (
      tester,
    ) async {
      final cubit = await _loadedCubit(
        FakeOperatorTourRepository(
          detail: sampleDetail(
            status: TourPackageStatus.pending,
            blockers: const [],
          ),
        ),
      );
      addTearDown(cubit.close);

      await _pumpEditor(tester, cubit);
      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();

      expect(find.textContaining('không thể chỉnh sửa'), findsOneWidget);
      expect(find.text('Đã sẵn sàng gửi phê duyệt.'), findsNothing);
      expect(find.textContaining('nhân viên'), findsWidgets);
      expect(find.text('Lưu bản nháp'), findsNothing);
      expect(find.text('Gửi phê duyệt'), findsNothing);
      expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        isFalse,
      );
    });

    testWidgets('a rejected package shows the Staff reason', (tester) async {
      final cubit = await _loadedCubit(
        FakeOperatorTourRepository(
          detail: sampleDetail(
            status: TourPackageStatus.rejected,
            rejectionReason: 'Description is too vague',
          ),
        ),
      );
      addTearDown(cubit.close);

      await _pumpEditor(tester, cubit);

      expect(find.textContaining('Description is too vague'), findsOneWidget);
      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi phê duyệt'), findsOneWidget);
    });

    testWidgets('submitting asks for confirmation and then saves and submits', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository(
        detail: sampleDetail(blockers: const []),
      );
      final cubit = await _loadedCubit(repository);
      addTearDown(cubit.close);
      await _pumpEditor(tester, cubit);
      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Gửi phê duyệt'));
      await tester.pumpAndSettle();
      expect(find.text('Gửi phê duyệt gói tour?'), findsOneWidget);
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(repository.submitted, isEmpty);

      await tester.tap(find.text('Gửi phê duyệt'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ghi chú gửi duyệt (tùy chọn)'),
        '  Context for Staff  ',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Gửi duyệt'));
      await tester.pumpAndSettle();

      expect(repository.updates, hasLength(1));
      expect(repository.updates.single.$2.cancellationPolicyTemplateId, 7);
      expect(repository.updates.single.$2.timeZoneId, 'Asia/Bangkok');
      expect(repository.updates.single.$2.categoryId, 3);
      expect(repository.submitted, [42]);
      expect(repository.submissionNotes, ['Context for Staff']);
    });

    testWidgets(
      'keeps the stored stops and departures when saving an unchanged draft',
      (tester) async {
        final repository = FakeOperatorTourRepository();
        final cubit = await _loadedCubit(repository);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);
        await tester.tap(find.text('Xem trước & lưu'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Lưu bản nháp'));
        await tester.pumpAndSettle();

        final saved = repository.updates.single.$2;
        expect(saved.itineraryItems.single.poiId, 11);
        expect(saved.itineraryItems.single.plannedTime, '08:00:00');
        expect(saved.schedules.single.minimumCapacity, 4);
        expect(saved.schedules.single.adultPrice, 1200000);
        expect(
          saved.schedules.single.startAtUtc.toUtc(),
          DateTime.utc(2027, 3, 1, 1),
        );
        expect(saved.destinationIds, [1, 2]);
      },
    );
  });

  group('tour list', () {
    Future<OperatorToursCubit> pumpList(
      WidgetTester tester,
      FakeOperatorTourRepository repository,
    ) async {
      // Wide enough that every status chip is built (the chip row scrolls horizontally).
      tester.view.physicalSize = const Size(2400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final cubit = OperatorToursCubit(
        listTours: ListTourPackagesUseCase(repository),
      );
      addTearDown(cubit.close);
      await cubit.load();
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => BlocProvider.value(
              value: cubit,
              child: const OperatorToursPage(),
            ),
          ),
          GoRoute(
            path: '/operator/tours/:tourId/edit',
            builder: (_, state) =>
                Scaffold(body: Text('edit ${state.pathParameters['tourId']}')),
          ),
          GoRoute(
            path: '/operator/tours/create',
            builder: (_, _) => const Scaffold(body: Text('create')),
          ),
        ],
      );
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      return cubit;
    }

    testWidgets('lists packages with their status and opens one to edit', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository()
        ..allTours = const [
          TourPackageSummary(
            id: 5,
            title: 'Ba Na day trip',
            status: TourPackageStatus.approved,
            basePrice: 900000,
            durationDays: 1,
            destination: 'Da Nang',
          ),
        ];
      await pumpList(tester, repository);

      expect(find.text('Ba Na day trip'), findsOneWidget);
      expect(find.textContaining('Đã duyệt (chưa đăng)'), findsWidgets);

      await tester.tap(find.text('Ba Na day trip'));
      await tester.pumpAndSettle();
      expect(find.text('edit 5'), findsOneWidget);
    });

    testWidgets('a status chip asks the server for that status', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository();
      await pumpList(tester, repository);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Bị từ chối'));
      await tester.pumpAndSettle();

      expect(repository.listCalls.last, (status: 'Rejected', page: 1));
    });

    testWidgets('a load failure is shown with a retry, not as an empty list', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository()
        ..allTours = const [
          TourPackageSummary(
            id: 1,
            title: 'FAIL',
            status: TourPackageStatus.draft,
            basePrice: 1,
            durationDays: 1,
            destination: '',
          ),
        ];
      await pumpList(tester, repository);

      expect(find.text('Thử lại'), findsOneWidget);
      expect(find.text('Chưa có gói tour nào.'), findsNothing);
    });

    testWidgets('the create button opens the create screen', (tester) async {
      await pumpList(tester, FakeOperatorTourRepository());

      await tester.tap(find.text('Tạo gói tour'));
      await tester.pumpAndSettle();

      expect(find.text('create'), findsOneWidget);
    });

    testWidgets('approved package with past publishedAtUtc shows Published', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository()
        ..allTours = [
          TourPackageSummary(
            id: 9,
            title: 'Live Coastal Tour',
            status: TourPackageStatus.approved,
            publishedAtUtc: DateTime.utc(2026, 1, 1),
            versionNo: 2,
            basePrice: 1200000,
            durationDays: 2,
            destination: 'Da Nang',
            upcomingDepartureCount: 3,
          ),
        ];
      await pumpList(tester, repository);

      expect(find.text('Live Coastal Tour'), findsOneWidget);
      expect(find.textContaining('v2 · Đang mở bán'), findsOneWidget);
      expect(find.textContaining('3 lịch khởi hành sắp tới'), findsOneWidget);
    });
  });

  group('deposit, packing tags, reopen, and version history', () {
    testWidgets('packing checklist tags and deposit setup persist on save', (
      tester,
    ) async {
      final repository = FakeOperatorTourRepository();
      final cubit = await _loadedCubit(repository);
      addTearDown(cubit.close);
      await _pumpEditor(tester, cubit);

      await tester.tap(find.widgetWithText(FilterChip, 'Giày thể thao'));
      await tester.tap(find.text('Cho phép đặt cọc'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Xem trước & lưu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Lưu bản nháp'));
      await tester.pumpAndSettle();

      final saved = repository.updates.single.$2;
      expect(saved.travellerRequirements, '- Giày thể thao');
      expect(saved.allowDeposit, isTrue);
      expect(saved.depositPercent, 30);
      expect(saved.balanceDueDaysBeforeDeparture, 7);
    });

    testWidgets(
      'published tour shows reopen departure, pending-change editor, and version history',
      (tester) async {
        final base = sampleDetail(
          id: 42,
          status: TourPackageStatus.approved,
          blockers: const [],
        );
        final liveDetail = TourPackageDetail(
          id: 42,
          title: base.title,
          description: base.description,
          status: TourPackageStatus.approved,
          publishedAtUtc: DateTime.utc(2026, 1, 1),
          versionNo: 2,
          basePrice: base.basePrice,
          durationDays: base.durationDays,
          destinationIds: base.destinationIds,
          destinationNames: base.destinationNames,
          cancellationPolicyTemplateId: base.cancellationPolicyTemplateId,
          itineraryItems: base.itineraryItems,
          departures: base.departures,
          reviewBlockers: const [],
          warnings: const [],
          canSubmitForReview: false,
          hasPrimaryImage: true,
          mediaCount: 1,
          versions: const [
            TourVersionHistoryItem(
              tourId: 41,
              versionNo: 1,
              status: TourPackageStatus.inactive,
            ),
            TourVersionHistoryItem(
              tourId: 42,
              versionNo: 2,
              status: TourPackageStatus.approved,
            ),
          ],
        );
        final cubit = await _loadedCubit(
          FakeOperatorTourRepository(detail: liveDetail),
        );
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);

        expect(find.text('Mở lịch khởi hành mới'), findsOneWidget);
        expect(find.text('Mở bản nháp chỉnh sửa'), findsOneWidget);
        expect(find.text('Tạo bản nháp v3'), findsOneWidget);

        await tester.tap(find.text('Xem trước & lưu'));
        await tester.pumpAndSettle();

        expect(find.text('Lịch sử phiên bản'), findsOneWidget);
        expect(find.textContaining('v1 · Ngừng hoạt động'), findsOneWidget);
        expect(find.textContaining('v2 · Đã duyệt (chưa đăng)'), findsWidgets);
      },
    );
    testWidgets(
      'edit route saves and submits a pending change without updating the live package',
      (tester) async {
        tester.view.physicalSize = const Size(900, 3200);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final now = DateTime.now().toUtc();
        final repository =
            FakeOperatorTourRepository(
                detail: sampleDetail(status: TourPackageStatus.approved),
              )
              ..pendingChange = (
                19,
                sampleDetail(
                  departures: [
                    TourDepartureDetail(
                      id: 51,
                      startAtUtc: now.add(const Duration(days: 30)),
                      endAtUtc: now.add(const Duration(days: 31)),
                      minimumCapacity: 4,
                      totalCapacity: 20,
                      reservedCapacity: 0,
                    ),
                    TourDepartureDetail(
                      id: 52,
                      startAtUtc: now.add(const Duration(days: 35)),
                      endAtUtc: now.add(const Duration(days: 36)),
                      minimumCapacity: 4,
                      totalCapacity: 20,
                      reservedCapacity: 0,
                      adultPrice: 1200000,
                    ),
                  ],
                ),
              );
        final cubit = await _loadedCubit(repository);
        addTearDown(cubit.close);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: cubit,
              child: const EditTourPackagePage(tourId: 42),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Mở bản nháp chỉnh sửa'));
        await tester.pumpAndSettle();
        expect(find.text('Bản nháp chỉnh sửa'), findsOneWidget);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Mô tả'),
          'Mô tả mới',
        );
        await tester.tap(find.text('Lịch khởi hành (2)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('20 chỗ · Người lớn 1000000 VND'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        final adultPriceField = find.widgetWithText(
          TextField,
          'Giá người lớn (VND nguyên)',
        );
        expect(tester.widget<TextField>(adultPriceField).controller!.text, '');
        await tester.enterText(
          find.widgetWithText(TextField, 'Điểm đón'),
          'Ga Đà Nẵng',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Lưu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem trước & lưu'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gửi phê duyệt'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gửi duyệt'));
        await tester.pumpAndSettle();
        expect(repository.pendingSaves.single.$2, 19);
        final schedules = repository.pendingSaves.single.$3.schedules;
        expect(schedules.first.meetingPoint, 'Ga Đà Nẵng');
        expect(
          schedules.first.startAtUtc.toUtc(),
          now.add(const Duration(days: 30)),
        );
        expect(
          schedules.map(
            (schedule) => (schedule.scheduleId, schedule.adultPrice),
          ),
          [(51, null), (52, 1200000)],
        );
        expect(repository.pendingSubmissions, [(42, 19)]);
        expect(repository.updates, isEmpty);
        expect(find.textContaining('Bản nháp đang chờ duyệt'), findsOneWidget);
      },
    );

    testWidgets(
      'refreshes warnings when duration or the first departure changes',
      (tester) async {
        final repo = FakeOperatorTourRepository();
        final cubit = await _loadedCubit(repo, previewWarnings: true);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);

        await tester.enterText(
          find.widgetWithText(TextFormField, 'Thời lượng (ngày)'),
          '2',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(repo.evaluatedWarningRequests.last.durationDays, 2);

        await tester.tap(find.text('Lịch khởi hành (1)'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thêm lịch khởi hành'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Xóa lịch khởi hành').first);
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(
          repo.evaluatedWarningRequests.last.firstDepartureStartAtUtc?.toUtc(),
          sampleDetail().departures.first.startAtUtc.add(
            const Duration(days: 7),
          ),
        );
      },
    );

    testWidgets(
      'uses the earliest Scheduled departure and skips earlier Cancelled departures for preview',
      (tester) async {
        final scheduled = DateTime.utc(2027, 3, 8, 1);
        final repo = FakeOperatorTourRepository(
          detail: sampleDetail(
            departures: [
              TourDepartureDetail(
                status: 'Cancelled',
                startAtUtc: scheduled.subtract(const Duration(days: 7)),
                endAtUtc: scheduled
                    .subtract(const Duration(days: 7))
                    .add(const Duration(hours: 8)),
                minimumCapacity: 1,
                totalCapacity: 20,
                reservedCapacity: 0,
              ),
              TourDepartureDetail(
                status: 'Scheduled',
                startAtUtc: scheduled,
                endAtUtc: scheduled.add(const Duration(hours: 8)),
                minimumCapacity: 1,
                totalCapacity: 20,
                reservedCapacity: 0,
              ),
            ],
          ),
        );
        final cubit = await _loadedCubit(repo, previewWarnings: true);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Thời lượng (ngày)'),
          '2',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();

        expect(
          repo.evaluatedWarningRequests.last.firstDepartureStartAtUtc?.toUtc(),
          scheduled,
        );
      },
    );

    testWidgets(
      'offers provider retry in the summary after a successful preview response reports an outage',
      (tester) async {
        var retries = 0;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TourReadinessSection(
                blockers: const [],
                poiNames: const {},
                warnings: const [
                  TourWarning(
                    code: 'travel_time_unverifiable',
                    reason: 'route_provider_unavailable',
                  ),
                ],
                onRetryWarnings: () => retries++,
              ),
            ),
          ),
        );

        expect(find.textContaining('Chưa thể kiểm tra'), findsOneWidget);
        expect(find.textContaining('route_provider_unavailable'), findsNothing);
        await tester.tap(find.text('Kiểm tra lại'));
        expect(retries, 1);
      },
    );

    testWidgets(
      'retries a provider-unavailable warning from the itinerary and clears it after recovery',
      (tester) async {
        final repo = FakeOperatorTourRepository()
          ..evaluatedWarningsResult = const [
            TourWarning(
              code: 'travel_time_unverifiable',
              reason: 'route_provider_unavailable',
              dayNo: 1,
              sequenceNo: 1,
            ),
          ];
        final cubit = await _loadedCubit(repo, previewWarnings: true);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);
        await tester.enterText(
          find.widgetWithText(TextFormField, 'Thời lượng (ngày)'),
          '2',
        );
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lịch trình (1)'));
        await tester.pumpAndSettle();

        expect(find.text('Thử lại'), findsOneWidget);
        repo.evaluatedWarningsResult = const [];
        await tester.tap(find.text('Thử lại'));
        await tester.pumpAndSettle();

        expect(repo.evaluatedWarningRequests, hasLength(2));
        expect(cubit.state.effectiveWarnings, isEmpty);
        expect(find.text('Thử lại'), findsNothing);
      },
    );

    testWidgets(
      'displays structured travel-time warnings inline in Step 2 and in Step 5 summary without raw codes',
      (tester) async {
        final base = sampleDetail(blockers: const []);
        final detailWithWarning = TourPackageDetail(
          id: base.id,
          title: base.title,
          description: base.description,
          status: base.status,
          basePrice: base.basePrice,
          durationDays: base.durationDays,
          destinationIds: base.destinationIds,
          destinationNames: base.destinationNames,
          cancellationPolicyTemplateId: base.cancellationPolicyTemplateId,
          timeZoneId: base.timeZoneId,
          transportMode: TourTransportMode.car,
          itineraryItems: const [
            TourItineraryItemDetail(
              dayNo: 1,
              sequenceNo: 1,
              poiId: 11,
              stayDurationMinutes: 60,
              plannedTime: '08:00:00',
            ),
            TourItineraryItemDetail(
              dayNo: 1,
              sequenceNo: 2,
              poiId: 12,
              stayDurationMinutes: 60,
              plannedTime: '09:15:00',
            ),
          ],
          departures: base.departures,
          reviewBlockers: const [],
          warnings: const [
            TourWarning(
              code: 'insufficient_travel_time',
              dayNo: 1,
              sequenceNo: 1,
              poiId: 11,
              targetSequenceNo: 2,
              targetPoiId: 12,
              fromPoiName: 'Chợ Hàn',
              toPoiName: 'Ngũ Hành Sơn',
              transportMode: TourTransportMode.car,
              requiredTravelMinutes: 120,
              availableMinutes: 15,
              shortfallMinutes: 105,
            ),
          ],
          canSubmitForReview: false,
          hasPrimaryImage: false,
          mediaCount: 0,
        );

        final repo = FakeOperatorTourRepository(detail: detailWithWarning);
        final cubit = await _loadedCubit(repo);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);

        // Jump to Step 2 by tapping its header title (stepper navigates via onStepTapped).
        await tester.tap(find.text('Lịch trình (2)'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(TourLegWarningInlineCard),
            matching: find.textContaining(
              'Chợ Hàn → Ngũ Hành Sơn cần khoảng 120 phút di chuyển',
            ),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('insufficient_travel_time'), findsNothing);

        // Step 5 readiness summary also shows the formatted warning & jump button.
        await tester.tap(find.text('Xem trước & lưu'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(TourReadinessSection),
            matching: find.textContaining('Thiếu 105 phút'),
          ),
          findsOneWidget,
        );
        expect(find.text('Sửa lịch trình'), findsOneWidget);
      },
    );

    testWidgets(
      'live published tour shows Hủy chuyến on scheduled departure and renders leg connector',
      (tester) async {
        final livePublished = TourPackageDetail(
          id: 42,
          title: 'Live Tour',
          description: 'Desc',
          status: TourPackageStatus.published,
          basePrice: 1200000,
          durationDays: 1,
          destinationIds: const [1],
          destinationNames: const ['Da Nang'],
          itineraryItems: const [
            TourItineraryItemDetail(
              dayNo: 1,
              sequenceNo: 1,
              poiId: 11,
              stayDurationMinutes: 60,
              plannedTime: '08:00:00',
            ),
            TourItineraryItemDetail(
              dayNo: 1,
              sequenceNo: 2,
              poiId: 12,
              stayDurationMinutes: 60,
              plannedTime: '10:00:00',
            ),
          ],
          departures: [
            TourDepartureDetail(
              id: 501,
              status: 'Scheduled',
              startAtUtc: DateTime.utc(2027, 4, 1, 1),
              endAtUtc: DateTime.utc(2027, 4, 1, 9),
              minimumCapacity: 1,
              totalCapacity: 20,
              reservedCapacity: 2,
            ),
            TourDepartureDetail(
              id: 502,
              status: 'Cancelled',
              startAtUtc: DateTime.utc(2027, 4, 8, 1),
              endAtUtc: DateTime.utc(2027, 4, 8, 9),
              minimumCapacity: 1,
              totalCapacity: 20,
              reservedCapacity: 0,
            ),
          ],
          reviewBlockers: const [],
          warnings: const [],
          canSubmitForReview: false,
          hasPrimaryImage: true,
          mediaCount: 1,
        );

        final repo = FakeOperatorTourRepository(detail: livePublished);
        final cubit = await _loadedCubit(repo);
        addTearDown(cubit.close);
        await _pumpEditor(tester, cubit);

        await tester.tap(find.text('Lịch khởi hành (2)'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const Key('tour-schedule-cancel-501')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('tour-schedule-cancel-502')), findsNothing);
        expect(find.textContaining('Đã hủy'), findsOneWidget);

        // Also verify resolved leg connector renders on a draft with liveLegs.
        final draftWithStops = sampleDetail(status: TourPackageStatus.draft);
        final draftDetail = TourPackageDetail(
          id: draftWithStops.id,
          title: draftWithStops.title,
          description: draftWithStops.description,
          status: TourPackageStatus.draft,
          basePrice: draftWithStops.basePrice,
          durationDays: 1,
          destinationIds: draftWithStops.destinationIds,
          destinationNames: draftWithStops.destinationNames,
          itineraryItems: livePublished.itineraryItems,
          departures: draftWithStops.departures,
          reviewBlockers: const [],
          warnings: const [],
          canSubmitForReview: true,
          hasPrimaryImage: true,
          mediaCount: 1,
        );
        final draftRepo = FakeOperatorTourRepository(detail: draftDetail)
          ..evaluatedLegsResult = const [
            TourItineraryLeg(
              dayNo: 1,
              fromSequenceNo: 1,
              toSequenceNo: 2,
              transportMode: TourTransportMode.car,
              travelMinutes: 15,
              availableMinutes: 60,
              idleMinutes: 45,
              status: 'Ok',
            ),
          ];
        final draftCubit = await _loadedCubit(draftRepo, previewWarnings: true);
        addTearDown(draftCubit.close);
        await _pumpEditor(tester, draftCubit);
        await draftCubit.evaluateItineraryWarningsNow(
          const TourItineraryWarningsEvaluationRequest(
            itineraryItems: [
              TourItineraryStopDraft(
                poiId: 11,
                dayNo: 1,
                sequenceNo: 1,
                stayDurationMinutes: 60,
                plannedTime: '08:00:00',
              ),
              TourItineraryStopDraft(
                poiId: 12,
                dayNo: 1,
                sequenceNo: 2,
                stayDurationMinutes: 60,
                plannedTime: '10:00:00',
              ),
            ],
            durationDays: 1,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Lịch trình (2)'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining(
            'Di chuyển ~15 phút (Ô tô / Xe du lịch) · Dư 45 phút',
          ),
          findsOneWidget,
        );
        expect(find.text('Kéo điểm sau lên 09:15'), findsOneWidget);
      },
    );
  });
}
