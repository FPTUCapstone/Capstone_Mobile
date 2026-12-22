import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:trip_mate_mobile/app/router/app_routes.dart';
import 'package:trip_mate_mobile/core/di/service_locator.dart';
import 'package:trip_mate_mobile/core/location/device_location_service.dart';
import 'package:trip_mate_mobile/features/stays/domain/stay_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/address_suggestion.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_detail.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_generation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/itinerary_stop.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/pending_explanation.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/selectable_poi_search_result.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/address_search_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/itinerary_repository.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/point_of_interest_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/address_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/create_itinerary_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/poi_search_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/helpers/create_itinerary_draft_store.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/create_itinerary_page.dart';
import 'package:trip_mate_mobile/shared/widgets/app_alert.dart';

void main() {
  Widget buildPage({
    ItineraryRepository? itineraryRepository,
    PointOfInterestRepository? poiRepository,
    StayFacility? initialStay,
  }) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (_) => CreateItineraryCubit(
          repository: itineraryRepository ?? _ItineraryRepository(),
        ),
      ),
      BlocProvider(
        create: (_) => PoiSearchCubit(
          locationService: _LocationService(),
          repository: poiRepository ?? _PoiRepository(),
        ),
      ),
    ],
    child: MaterialApp(home: CreateItineraryPage(initialStay: initialStay)),
  );

  testWidgets('pre-populates initialPoi in the planning form immediately', (
    tester,
  ) async {
    const poi = SelectablePoi(
      id: 77,
      name: 'Chùa Cầu Hội An',
      latitude: 15.877,
      longitude: 108.326,
      averageVisitDurationMinutes: 45,
      openingHoursKnown: true,
      hasShelter: false,
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) =>
                CreateItineraryCubit(repository: _ItineraryRepository()),
          ),
          BlocProvider(
            create: (_) => PoiSearchCubit(
              locationService: _LocationService(),
              repository: _PoiRepository(),
            ),
          ),
        ],
        child: const MaterialApp(home: CreateItineraryPage(initialPoi: poi)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Chùa Cầu Hội An'), findsWidgets);
  });

  testWidgets('keeps what was entered when the page is opened again', (
    tester,
  ) async {
    serviceLocator.registerSingleton(CreateItineraryDraftStore());
    addTearDown(serviceLocator.unregister<CreateItineraryDraftStore>);
    await tester.pumpWidget(buildPage());
    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    expect(find.text('Vị trí hiện tại'), findsOneWidget);
  });

  testWidgets('keeps duration and budget, and moves a past start forward', (
    tester,
  ) async {
    final store = CreateItineraryDraftStore();
    serviceLocator.registerSingleton(store);
    addTearDown(serviceLocator.unregister<CreateItineraryDraftStore>);
    store.draft = (
      startLocation: null,
      startLabel: 'Điểm đã nhập',
      explorationPoi: null,
      endPoi: null,
      mandatoryPois: const [],
      startAt: DateTime.utc(2020, 1, 1, 9, 30),
      endTime: const TimeOfDay(hour: 14, minute: 30),
      availableMinutes: 300,
      durationError: null,
      transportMode: TransportMode.car,
      restPreference: RestPreference.auto,
      returnToStart: true,
      searchRadiusKm: 25,
      lunchBreak: false,
      budgetText: '500000',
      budgetVnd: 500000,
      budgetError: null,
      dayCount: 1,
      tripTitle: '',
      dayHours: const [],
      lodgingPoi: null,
    );
    // Tall enough for the lazy list to build every card.
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    expect(find.text('Điểm đã nhập'), findsOneWidget);
    expect(find.text('09:30'), findsOneWidget);
    expect(find.text('01/01/2020'), findsNothing);
    expect(find.text('25 km'), findsOneWidget);
  });

  testWidgets('offers GPS and POI selection instead of coordinate entry', (
    tester,
  ) async {
    await tester.pumpWidget(buildPage());

    expect(find.text('Dùng vị trí hiện tại'), findsOneWidget);
    expect(find.byKey(const Key('choose_start_place_field')), findsOneWidget);
    expect(find.textContaining('latitude', findRichText: true), findsNothing);
    expect(find.textContaining('longitude', findRichText: true), findsNothing);

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    expect(find.text('Vị trí hiện tại'), findsOneWidget);
  });

  testWidgets('shows progress while the current location is pending', (
    tester,
  ) async {
    final pending = Completer<DeviceLocation>();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) =>
                CreateItineraryCubit(repository: _ItineraryRepository()),
          ),
          BlocProvider(
            create: (_) => PoiSearchCubit(
              locationService: _LocationService(pending),
              repository: _PoiRepository(),
            ),
          ),
        ],
        child: const MaterialApp(home: CreateItineraryPage()),
      ),
    );

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pump();

    expect(find.text('Đang tìm vị trí…'), findsOneWidget);
    expect(find.text('Dùng vị trí hiện tại'), findsNothing);
    final button = tester.widget<FilledButton>(
      find.byKey(const Key('use_current_location_button')),
    );
    expect(button.onPressed, isNull);

    pending.complete(const DeviceLocation(latitude: 16.0, longitude: 108.2));
    await tester.pumpAndSettle();

    expect(find.text('Vị trí hiện tại'), findsOneWidget);
    expect(find.text('Dùng vị trí hiện tại'), findsOneWidget);
  });

  testWidgets('does not show Public transit as a transport option', (
    tester,
  ) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Phương tiện di chuyển'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Phương tiện công cộng'), findsNothing);
    expect(find.text('Public transit'), findsNothing);
    expect(find.byKey(const ValueKey('transport_motorbike')), findsOneWidget);
    expect(find.byKey(const ValueKey('transport_walking')), findsOneWidget);
    expect(find.byKey(const ValueKey('transport_car')), findsOneWidget);
  });

  testWidgets('shows search radius slider and optional budget field', (
    tester,
  ) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('1 km (Gần)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.byType(Slider), findsOneWidget);
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.min, 1);
    expect(slider.max, 100);
    expect(slider.divisions, 99);
    expect(find.byKey(const Key('search_radius_map_card')), findsOneWidget);
    expect(find.text('Bản đồ khu vực & Bán kính tìm kiếm'), findsOneWidget);
    expect(find.text('Bán kính tìm kiếm'), findsOneWidget);
    expect(find.text('1 km (Gần)'), findsOneWidget);
    expect(find.text('50 km (Ngoại ô)'), findsOneWidget);
    expect(find.text('100 km (Liên tỉnh)'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Ngân sách (VNĐ, tùy chọn)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Ngân sách (VNĐ, tùy chọn)'), findsOneWidget);
  });

  testWidgets('warns when the search radius is above 30 km', (tester) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Bán kính tìm kiếm'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('wide_radius_warning')), findsNothing);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(30);
    await tester.pump();
    expect(find.byKey(const Key('wide_radius_warning')), findsNothing);

    tester.widget<Slider>(find.byType(Slider)).onChanged!(31);
    await tester.pump();
    expect(find.byKey(const Key('wide_radius_warning')), findsOneWidget);
  });

  testWidgets(
    'uses the stay coordinates only after the traveler starts planning',
    (tester) async {
      final pending = Completer<GeneratedItinerary>();
      final repository = _DeferredItineraryRepository(pending);
      await tester.pumpWidget(
        buildPage(
          itineraryRepository: repository,
          poiRepository: _SinglePoiRepository(),
          initialStay: StayFacility(
            poiId: 12,
            name: 'Khách sạn Sông Hàn',
            address: '12 Bạch Đằng',
            latitude: 16.07,
            longitude: 108.22,
            acceptingRequests: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final field = find.byKey(const Key('choose_start_place_field'));
      expect(
        find.descendant(of: field, matching: find.textContaining('Sông Hàn')),
        findsOneWidget,
      );
      expect(find.text('Vị trí hiện tại'), findsNothing);

      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Da Nang Beach'));
      await tester.pumpAndSettle();
      expect(repository.lastRequest, isNull);

      await tester.tap(
        find.widgetWithText(FilledButton, 'Tạo lịch trình tối ưu'),
      );
      await tester.pump();

      final request = repository.lastRequest!;
      expect(request.startLatitude, 16.07);
      expect(request.startLongitude, 108.22);
      expect(request.startLocationName, 'Khách sạn Sông Hàn · 12 Bạch Đằng');
      expect(request.returnToStart, isTrue);
      expect(request.mandatoryPoiIds, [1]);

      pending.completeError(Exception('Failed to generate'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('must-see picker excludes stays and still allows restaurants', (
    tester,
  ) async {
    final repository = _RecordingPoiRepository();
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) =>
                CreateItineraryCubit(repository: _ItineraryRepository()),
          ),
          BlocProvider(
            create: (_) => PoiSearchCubit(
              locationService: _LocationService(),
              repository: repository,
            ),
          ),
        ],
        child: const MaterialApp(home: CreateItineraryPage()),
      ),
    );
    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Thêm điểm nhất định ghé'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm điểm nhất định ghé'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
      'Museum',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(repository.excludeFoodAndDrink, [false, false]);
    expect(repository.excludeAccommodation, [true, true]);
    // DN-01: the hours shown are those of the trip day, not today.
    final days = repository.visitDates
        .map((d) => d == null ? null : DateTime(d.year, d.month, d.day))
        .toSet();
    expect(days, hasLength(1));
    expect(days.single, isNotNull);
  });

  testWidgets('generate button is always visible in the sticky footer', (
    tester,
  ) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(FilledButton, 'Tạo lịch trình tối ưu'),
      findsOneWidget,
    );
  });

  testWidgets('rejects a non-positive budget instead of omitting it', (
    tester,
  ) async {
    await tester.pumpWidget(buildPage());
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Ngân sách (VNĐ, tùy chọn)'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Ngân sách (VNĐ, tùy chọn)'),
      '0',
    );
    await tester.pump();

    expect(
      find.text('Nhập ngân sách lớn hơn 0 hoặc để trống.'),
      findsOneWidget,
    );
  });

  group('time available', () {
    Future<void> showTimeSection(WidgetTester tester) async {
      await tester.pumpWidget(buildPage());
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('available_time_helper')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    String helperText(WidgetTester tester) => tester
        .widget<Text>(find.byKey(const Key('available_time_helper')))
        .data!;

    String fieldValue(WidgetTester tester, Key fieldKey) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(fieldKey),
            matching: find.byType(Text),
          ),
        )
        .data!;

    Future<void> pickEndTime(
      WidgetTester tester, {
      required int hour,
      int minute = 0,
    }) async {
      await tester.ensureVisible(find.byKey(const Key('end_time_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('end_time_field')));
      await tester.pumpAndSettle();
      final hourWheel = tester.widget<ListWheelScrollView>(
        find.byKey(const Key('hour_wheel')),
      );
      final minuteWheel = tester.widget<ListWheelScrollView>(
        find.byKey(const Key('minute_wheel')),
      );
      (hourWheel.controller! as FixedExtentScrollController).jumpToItem(hour);
      (minuteWheel.controller! as FixedExtentScrollController).jumpToItem(
        minute ~/ 5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận giờ'));
      await tester.pumpAndSettle();
    }

    Future<void> pickStartTime(
      WidgetTester tester, {
      required int hour,
      int minute = 0,
    }) async {
      await tester.ensureVisible(find.byKey(const Key('start_time_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('start_time_field')));
      await tester.pumpAndSettle();
      final hourWheel = tester.widget<ListWheelScrollView>(
        find.byKey(const Key('hour_wheel')),
      );
      final minuteWheel = tester.widget<ListWheelScrollView>(
        find.byKey(const Key('minute_wheel')),
      );
      (hourWheel.controller! as FixedExtentScrollController).jumpToItem(hour);
      (minuteWheel.controller! as FixedExtentScrollController).jumpToItem(
        minute ~/ 5,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận giờ'));
      await tester.pumpAndSettle();
    }

    testWidgets('session preset updates start and end time fields', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showTimeSection(tester);
      await tester.ensureVisible(
        find.byKey(const Key('session_preset_morning')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session_preset_morning')));
      await tester.pump();

      expect(fieldValue(tester, const Key('start_time_field')), '08:00');
      expect(fieldValue(tester, const Key('end_time_field')), '12:00');
      expect(helperText(tester), contains('Thời lượng 4 giờ'));
    });

    testWidgets(
      'accepts start and end range up to 16 hours including overnight',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(412, 915));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await showTimeSection(tester);

        await tester.ensureVisible(
          find.byKey(const Key('session_preset_evening')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('session_preset_evening')));
        await tester.pump();

        // 17:30 -> 08:45 next day = 15h15m (<= 16h)
        await pickEndTime(tester, hour: 8, minute: 45);

        expect(
          helperText(tester),
          startsWith('Từ 1 giờ đến 16 giờ. Thời lượng 15 giờ 15 phút'),
        );
      },
    );

    testWidgets('rejects range less than one hour', (tester) async {
      await showTimeSection(tester);
      await tester.ensureVisible(
        find.byKey(const Key('session_preset_morning')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session_preset_morning')));
      await tester.pump();

      // 08:00 -> 08:45 = 45m
      await pickEndTime(tester, hour: 8, minute: 45);

      expect(helperText(tester), 'Thời lượng tối thiểu là 1 giờ.');
    });

    testWidgets('accepts a trip of exactly 16 hours', (tester) async {
      await showTimeSection(tester);
      await tester.ensureVisible(
        find.byKey(const Key('session_preset_morning')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session_preset_morning')));
      await tester.pump();

      // 08:00 -> 00:00 next day = 16h
      await pickEndTime(tester, hour: 0, minute: 0);

      expect(helperText(tester), contains('Thời lượng 16 giờ'));
      expect(
        helperText(tester),
        isNot('Lịch trình tối đa 16 giờ trong một ngày.'),
      );
    });

    testWidgets('rejects more than 16 hours', (tester) async {
      await showTimeSection(tester);
      await tester.ensureVisible(
        find.byKey(const Key('session_preset_morning')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session_preset_morning')));
      await tester.pump();

      // 08:00 -> 00:05 next day = 16h05m
      await pickEndTime(tester, hour: 0, minute: 5);

      expect(helperText(tester), 'Lịch trình tối đa 16 giờ trong một ngày.');
    });

    testWidgets('BUG-14: an end before the start is called just that', (
      tester,
    ) async {
      await showTimeSection(tester);
      await tester.ensureVisible(
        find.byKey(const Key('session_preset_morning')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('session_preset_morning')));
      await tester.pump();

      // 08:00 -> 07:00
      await pickEndTime(tester, hour: 7, minute: 0);

      expect(helperText(tester), 'Giờ kết thúc phải sau giờ xuất phát.');
    });

    testWidgets(
      'auto-shifts end time forward when moving start time invalidates old range',
      (tester) async {
        await showTimeSection(tester);
        await tester.ensureVisible(
          find.byKey(const Key('session_preset_morning')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('session_preset_morning')));
        await tester.pump();

        // Morning was 08:00 -> 12:00 (4h). Move start to 19:30 -> end becomes 23:30 (4h).
        await pickStartTime(tester, hour: 19, minute: 30);

        expect(fieldValue(tester, const Key('start_time_field')), '19:30');
        expect(fieldValue(tester, const Key('end_time_field')), '23:30');
        expect(helperText(tester), contains('Thời lượng 4 giờ'));
      },
    );

    testWidgets('offers session presets and no multi-day preset', (
      tester,
    ) async {
      await showTimeSection(tester);

      expect(find.byKey(const Key('session_preset_morning')), findsOneWidget);
      expect(find.byKey(const Key('session_preset_afternoon')), findsOneWidget);
      expect(find.byKey(const Key('session_preset_full_day')), findsOneWidget);
      expect(find.byKey(const Key('session_preset_evening')), findsOneWidget);
      expect(find.text('2 ngày'), findsNothing);
    });

    testWidgets('opens Vietnamese Coastal date and wheel time bottom sheets', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showTimeSection(tester);
      await tester.ensureVisible(find.byKey(const Key('start_date_field')));
      await tester.pumpAndSettle();

      // Open Start Date bottom sheet and pick "Ngày mai"
      await tester.tap(find.byKey(const Key('start_date_field')));
      await tester.pumpAndSettle();
      expect(find.text('Chọn ngày bắt đầu'), findsOneWidget);
      expect(find.text('Hôm nay'), findsOneWidget);
      expect(find.text('Ngày mai'), findsOneWidget);
      expect(find.text('Cuối tuần'), findsOneWidget);
      await tester.tap(find.text('Ngày mai'));
      await tester.pump();
      await tester.tap(find.text('Xác nhận ngày'));
      await tester.pumpAndSettle();
      expect(find.text('Chọn ngày bắt đầu'), findsNothing);

      // Open Start Time wheel bottom sheet and pick "08:00"
      await tester.tap(find.byKey(const Key('start_time_field')));
      await tester.pumpAndSettle();
      expect(find.text('Chọn giờ xuất phát'), findsOneWidget);
      expect(find.byKey(const Key('hour_wheel')), findsOneWidget);
      expect(find.byKey(const Key('minute_wheel')), findsOneWidget);
      await tester.tap(find.text('08:00').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận giờ'));
      await tester.pumpAndSettle();
      expect(fieldValue(tester, const Key('start_time_field')), '08:00');
    });
  });

  testWidgets('disables budget field while generation is in flight', (
    tester,
  ) async {
    final completer = Completer<GeneratedItinerary>();
    final itineraryRepository = _DeferredItineraryRepository(completer);
    final poiRepository = _SinglePoiRepository();

    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider(
            create: (_) =>
                CreateItineraryCubit(repository: itineraryRepository),
          ),
          BlocProvider(
            create: (_) => PoiSearchCubit(
              locationService: _LocationService(),
              repository: poiRepository,
            ),
          ),
        ],
        child: const MaterialApp(home: CreateItineraryPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
      'Da Nang',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Da Nang Beach'));
    await tester.pumpAndSettle();

    final budgetFieldFinder = find.widgetWithText(
      TextField,
      'Ngân sách (VNĐ, tùy chọn)',
    );
    await tester.scrollUntilVisible(
      budgetFieldFinder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.enterText(budgetFieldFinder, '500000');
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(budgetFieldFinder).enabled, isTrue);

    final generateButton = find.widgetWithText(
      FilledButton,
      'Tạo lịch trình tối ưu',
    );
    await tester.tap(generateButton);
    await tester.pump();

    expect(tester.widget<TextField>(budgetFieldFinder).enabled, isFalse);

    completer.completeError(Exception('Failed to generate'));
    await tester.pumpAndSettle();

    // The failure scrolls the form up to its reason.
    await tester.scrollUntilVisible(
      budgetFieldFinder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.widget<TextField>(budgetFieldFinder).enabled, isTrue);
  });

  group('UC-10 pending explanation handoff', () {
    GeneratedItinerary generated({required bool pending}) => GeneratedItinerary(
      schedulingRequestId: 1,
      itineraryId: 42,
      title: 'Trip',
      status: 'Draft',
      totalEstimatedCost: 0,
      totalDurationMinutes: 60,
      explanationPending: pending,
      items: [
        GeneratedItineraryItem(
          sequenceNo: 1,
          itemKind: ItineraryItemKind.visit,
          plannedArrival: DateTime.utc(2026, 9, 20, 1),
          plannedDeparture: DateTime.utc(2026, 9, 20, 2),
          stayDurationMinutes: 60,
          isMandatory: false,
          friendlyExplanation: ' Template ',
        ),
      ],
    );

    /// Generates an itinerary and returns the `extra` the detail route got.
    Future<Object?> generateAndCaptureExtra(
      WidgetTester tester,
      GeneratedItinerary result,
    ) async {
      Object? extra;
      final completer = Completer<GeneratedItinerary>();
      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const CreateItineraryPage()),
          GoRoute(
            path: AppRoutes.itineraryDetail,
            name: AppRouteNames.itineraryDetail,
            builder: (_, state) {
              extra = state.extra;
              return const Scaffold(body: Text('detail page'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => CreateItineraryCubit(
                repository: _DeferredItineraryRepository(completer),
              ),
            ),
            BlocProvider(
              create: (_) => PoiSearchCubit(
                locationService: _LocationService(),
                repository: _SinglePoiRepository(),
              ),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Da Nang',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Da Nang Beach'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(FilledButton, 'Tạo lịch trình tối ưu'),
      );
      await tester.pump();
      completer.complete(result);
      await tester.pumpAndSettle();
      expect(find.text('detail page'), findsOneWidget);
      return extra;
    }

    testWidgets('passes a pending explanation to the detail route', (
      tester,
    ) async {
      final extra = await generateAndCaptureExtra(
        tester,
        generated(pending: true),
      );

      expect(extra, isA<PendingExplanation>());
      final pending = extra! as PendingExplanation;
      expect(pending.itineraryId, 42);
      expect(pending.template, {1: 'Template'});
    });

    testWidgets('passes nothing when the explanation is not pending', (
      tester,
    ) async {
      final extra = await generateAndCaptureExtra(
        tester,
        generated(pending: false),
      );

      expect(extra, isNull);
    });
  });

  testWidgets(
    'opens the POI picker when the cubits are provided inside the route',
    (tester) async {
      // Mirrors AppRouter: providers wrap the page, not the Navigator, so the
      // modal sheet's route is outside their subtree.
      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    CreateItineraryCubit(repository: _ItineraryRepository()),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _LocationService(),
                  repository: _ScopedPoiRepository(),
                ),
              ),
              BlocProvider(
                create: (_) =>
                    AddressSearchCubit(repository: _AddressRepository()),
              ),
            ],
            child: const CreateItineraryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('choose_start_place_field')));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.widgetWithText(TextField, 'Địa chỉ hoặc tên địa điểm'),
        findsOneWidget,
      );
    },
  );

  Future<void> pumpWithAddresses(
    WidgetTester tester,
    _AddressRepository addressRepository,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  CreateItineraryCubit(repository: _ItineraryRepository()),
            ),
            BlocProvider(
              create: (_) => PoiSearchCubit(
                locationService: _LocationService(),
                repository: _ScopedPoiRepository(),
              ),
            ),
            BlocProvider(
              create: (_) => AddressSearchCubit(repository: addressRepository),
            ),
          ],
          child: const CreateItineraryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('starting point accepts a typed street address', (tester) async {
    final addresses = _AddressRepository(
      results: const [
        AddressSuggestion(
          name: '123 Nguyễn Văn Linh',
          fullAddress: '123 Nguyễn Văn Linh, Hải Châu, Đà Nẵng, Việt Nam',
          latitude: 16.0603,
          longitude: 108.2105,
        ),
      ],
    );
    await pumpWithAddresses(tester, addresses);

    await tester.tap(find.byKey(const Key('choose_start_place_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Địa chỉ hoặc tên địa điểm'),
      '123 nguyen van linh',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(addresses.queries, ['123 nguyen van linh']);
    expect(find.text('Địa chỉ'), findsOneWidget);
    expect(find.text('Địa điểm'), findsOneWidget);
    await tester.tap(find.text('123 Nguyễn Văn Linh'));
    await tester.pumpAndSettle();

    expect(addresses.resolved, ['123 Nguyễn Văn Linh']);
    expect(
      find.text('123 Nguyễn Văn Linh, Hải Châu, Đà Nẵng, Việt Nam'),
      findsOneWidget,
    );
    // Explore around is now unlocked (tapping opens the POI picker)
    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    expect(find.text('Chọn địa điểm'), findsOneWidget);
  });

  testWidgets('a catalog place can still be the starting point', (
    tester,
  ) async {
    await pumpWithAddresses(tester, _AddressRepository());

    await tester.tap(find.byKey(const Key('choose_start_place_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Địa chỉ hoặc tên địa điểm'),
      'Scope',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Không tìm thấy địa chỉ phù hợp.'), findsOneWidget);
    await tester.tap(find.text('POI in Scope A'));
    await tester.pumpAndSettle();

    expect(find.text('POI in Scope A'), findsOneWidget);
    expect(find.text('Chưa chọn điểm xuất phát'), findsNothing);
  });

  testWidgets('without Mapbox the start search covers catalog places only', (
    tester,
  ) async {
    final addresses = _AddressRepository(isAvailable: false);
    await pumpWithAddresses(tester, addresses);

    await tester.tap(find.byKey(const Key('choose_start_place_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tên địa điểm'),
      'Scope',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('Địa chỉ'), findsNothing);
    expect(find.text('POI in Scope A'), findsOneWidget);
    expect(addresses.queries, isEmpty);
  });

  testWidgets('invalidates stale POI results when picker scope changes', (
    tester,
  ) async {
    final poiRepository = _ScopedPoiRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  CreateItineraryCubit(repository: _ItineraryRepository()),
            ),
            BlocProvider(
              create: (_) => PoiSearchCubit(
                locationService: _LocationService(),
                repository: poiRepository,
              ),
            ),
            BlocProvider(
              create: (_) =>
                  AddressSearchCubit(repository: _AddressRepository()),
            ),
          ],
          child: const CreateItineraryPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('choose_start_place_field')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Địa chỉ hoặc tên địa điểm'),
      'ScopeA',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();

    expect(find.text('POI in Scope A'), findsOneWidget);

    Navigator.of(tester.element(find.text('POI in Scope A'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
      'Explore',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('POI in Scope B'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Thêm điểm nhất định ghé'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm điểm nhất định ghé'));
    await tester.pumpAndSettle();

    // Auto-loading Mandatory clears stale Scope A results and fetches Scope B.
    expect(find.text('POI in Scope A'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('POI in Scope B'),
      ),
      findsOneWidget,
    );

    // Reopening Start Place picker (Scope A, no near location) invalidates Scope B.
    Navigator.of(
      tester.element(find.textContaining('POI in Scope B').last),
    ).pop();
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('choose_start_place_field')),
      -300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('choose_start_place_field')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.textContaining('POI in Scope B'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.text('POI in Scope A'),
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    'auto-binds primary POI with badge when exploration area is selected',
    (tester) async {
      final poiRepository = _ScopedPoiRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    CreateItineraryCubit(repository: _ItineraryRepository()),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _LocationService(),
                  repository: poiRepository,
                ),
              ),
              BlocProvider(
                create: (_) =>
                    AddressSearchCubit(repository: _AddressRepository()),
              ),
            ],
            child: const CreateItineraryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();

      // Verify quick suggestion chips exist in the exploration sheet
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Bà Nà Hills'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(BottomSheet),
          matching: find.text('Sơn Trà'),
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Explore',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      await tester.tap(find.text('POI in Scope B'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('3. Điểm nhất định ghé (tùy chọn)'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      // Primary POI is auto-bound with badge
      expect(find.text('POI in Scope B (Điểm chính)'), findsOneWidget);

      // Deleting the only primary chip resets exploration to unselected.
      final chip = tester.widget<InputChip>(find.byType(InputChip).first);
      chip.onDeleted!();
      await tester.pumpAndSettle();

      expect(find.text('POI in Scope B (Điểm chính)'), findsNothing);

      // Scroll back up to verify exploration field cleared to placeholder
      await tester.scrollUntilVisible(
        find.byKey(const Key('explore_around_field')),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('POI in Scope B'), findsNothing);
      expect(find.text('Chọn khu vực hoặc điểm tham quan...'), findsOneWidget);
    },
  );

  testWidgets(
    'displays travel feasibility warning when round-trip travel exceeds 50% of available time',
    (tester) async {
      final poiRepository = _ScopedPoiRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    CreateItineraryCubit(repository: _ItineraryRepository()),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _LocationService(),
                  repository: poiRepository,
                ),
              ),
              BlocProvider(
                create: (_) =>
                    AddressSearchCubit(repository: _AddressRepository()),
              ),
            ],
            child: const CreateItineraryPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('explore_around_field')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Explore',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      await tester.tap(find.text('POI in Scope B'));
      await tester.pumpAndSettle();

      // Switch to Walking mode via chip tap
      final walkingChip = find.byKey(const ValueKey('transport_walking'));
      await tester.scrollUntilVisible(
        walkingChip,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(walkingChip);
      await tester.pumpAndSettle();
      await tester.tap(walkingChip);
      await tester.pumpAndSettle();

      // Set time range to 4 hours via Morning preset ("Sáng" 08:00–12:00)
      final morningChip = find.byKey(const Key('session_preset_morning'));
      await tester.scrollUntilVisible(
        morningChip,
        -200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(morningChip);
      await tester.pumpAndSettle();
      await tester.tap(morningChip);
      await tester.pumpAndSettle();

      // Scroll up to check feasibility warning alert
      await tester.scrollUntilVisible(
        find.byType(AppAlert),
        -300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining('Thời gian di chuyển 2 chiều'),
        findsOneWidget,
      );
    },
  );

  testWidgets('lunch break switch defaults false and submits lunchBreak true', (
    tester,
  ) async {
    final store = CreateItineraryDraftStore();
    serviceLocator.registerSingleton(store);
    addTearDown(serviceLocator.unregister<CreateItineraryDraftStore>);
    final completer = Completer<GeneratedItinerary>();
    final itineraryRepository = _DeferredItineraryRepository(completer);

    final router = GoRouter(
      initialLocation: AppRoutes.createItinerary,
      routes: [
        GoRoute(
          path: AppRoutes.createItinerary,
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider(
                create: (_) =>
                    CreateItineraryCubit(repository: itineraryRepository),
              ),
              BlocProvider(
                create: (_) => PoiSearchCubit(
                  locationService: _LocationService(),
                  repository: _SinglePoiRepository(),
                ),
              ),
            ],
            child: const CreateItineraryPage(),
          ),
        ),
        GoRoute(
          name: AppRouteNames.itineraryDetail,
          path: AppRoutes.itineraryDetail,
          builder: (_, state) =>
              Text('Navigated detail ${state.pathParameters['itineraryId']}'),
        ),
      ],
    );

    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dùng vị trí hiện tại'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('explore_around_field')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
      'Da Nang',
    );
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Da Nang Beach'));
    await tester.pumpAndSettle();

    final lunchSwitchFinder = find.byKey(const Key('lunch_break_switch'));
    await tester.scrollUntilVisible(
      lunchSwitchFinder,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Nghỉ trưa 45 phút'), findsOneWidget);
    expect(tester.widget<Switch>(lunchSwitchFinder).value, isFalse);

    await tester.tap(lunchSwitchFinder);
    await tester.pumpAndSettle();
    expect(tester.widget<Switch>(lunchSwitchFinder).value, isTrue);
    expect(store.draft?.lunchBreak, isTrue);

    await tester.tap(
      find.widgetWithText(FilledButton, 'Tạo lịch trình tối ưu'),
    );
    await tester.pump();
    expect(itineraryRepository.lastRequest?.lunchBreak, isTrue);
    completer.complete(
      const GeneratedItinerary(
        schedulingRequestId: 10,
        itineraryId: 99,
        title: 'Lịch trình vượt giờ',
        status: 'Draft',
        totalEstimatedCost: 0,
        totalDurationMinutes: 600,
        items: [],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Navigated detail 99'), findsOneWidget);
  });

  testWidgets(
    'mandatory POI search omits radiusKm and renders distance in km',
    (tester) async {
      final poiRepository = _RecordingSearchParamsPoiRepository();

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  CreateItineraryCubit(repository: _ItineraryRepository()),
            ),
            BlocProvider(
              create: (_) => PoiSearchCubit(
                locationService: _LocationService(),
                repository: poiRepository,
              ),
            ),
          ],
          child: const MaterialApp(home: CreateItineraryPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Cả ngày'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cả ngày'));
      await tester.pumpAndSettle();

      final addMandatory = find.text('Thêm điểm nhất định ghé');
      await tester.scrollUntilVisible(
        addMandatory,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(addMandatory);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Far',
      );
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(poiRepository.calls.length, 2);
      expect(poiRepository.calls.last.latitude, 16.0);
      expect(poiRepository.calls.last.longitude, 108.2);
      expect(poiRepository.calls.last.radiusKm, isNull);
      expect(find.textContaining('Đèo Hải Vân'), findsOneWidget);
      expect(find.textContaining('km'), findsAtLeastNWidgets(2));
    },
  );

  testWidgets(
    'mandatory POI picker auto-loads on open, shares suggestion chips & hours filter, and auto-searches on typing',
    (tester) async {
      final poiRepository = _HoursAwarePoiRepository();

      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) =>
                  CreateItineraryCubit(repository: _ItineraryRepository()),
            ),
            BlocProvider(
              create: (_) => PoiSearchCubit(
                locationService: _LocationService(),
                repository: poiRepository,
              ),
            ),
          ],
          child: const MaterialApp(home: CreateItineraryPage()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Dùng vị trí hiện tại'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('Cả ngày'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cả ngày'));
      await tester.pumpAndSettle();

      final addMandatory = find.text('Thêm điểm nhất định ghé');
      await tester.scrollUntilVisible(
        addMandatory,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(addMandatory);
      await tester.pumpAndSettle();

      // Drag handle bar is disabled and list is auto-populated immediately.
      final sheet = tester.widget<BottomSheet>(find.byType(BottomSheet));
      expect(sheet.showDragHandle, isFalse);
      expect(poiRepository.queries, ['']);
      expect(find.text('Bảo tàng Chăm'), findsOneWidget);
      expect(find.text('Chợ đêm Sơn Trà'), findsOneWidget);
      expect(find.text('Địa điểm Đóng Cửa'), findsOneWidget);
      expect(find.text('Bà Nà Hills'), findsOneWidget);
      expect(find.text('Tất cả (3)'), findsOneWidget);
      expect(find.text('Mở hợp giờ đi (1)'), findsOneWidget);
      expect(find.text('07:00–17:00'), findsOneWidget);
      expect(find.text('18:00–23:30'), findsOneWidget);

      // Filter pill hides closed AND outside-window (amber) POIs, matching Web & Preview.
      await tester.tap(find.text('Mở hợp giờ đi (1)'));
      await tester.pumpAndSettle();
      expect(find.text('Bảo tàng Chăm'), findsOneWidget);
      expect(find.text('Chợ đêm Sơn Trà'), findsNothing);
      expect(find.text('Địa điểm Đóng Cửa'), findsNothing);

      await tester.tap(find.text('Tất cả (3)'));
      await tester.pumpAndSettle();

      // Typing triggers debounced auto-search without tapping Search.
      await tester.enterText(
        find.widgetWithText(TextField, 'Tìm kiếm địa điểm'),
        'Sơn Trà',
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(poiRepository.queries.last, 'Sơn Trà');
      expect(find.text('Chợ đêm Sơn Trà'), findsOneWidget);
    },
  );
}

final class _ItineraryRepository implements ItineraryRepository {
  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> getById(int itineraryId) =>
      throw UnimplementedError();

  @override
  Future<ItineraryDetail> accept(int itineraryId) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) => throw UnimplementedError();
}

final class _DeferredItineraryRepository implements ItineraryRepository {
  _DeferredItineraryRepository(this._completer);

  final Completer<GeneratedItinerary> _completer;
  ItineraryGenerationRequest? lastRequest;

  @override
  Future<GeneratedItinerary> generate({
    required ItineraryGenerationRequest request,
    required String idempotencyKey,
  }) {
    lastRequest = request;
    return _completer.future;
  }

  @override
  Future<ItineraryDetail> getById(int itineraryId) =>
      throw UnimplementedError();

  @override
  Future<ItineraryDetail> accept(int itineraryId) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> regenerate({
    required int itineraryId,
    required String idempotencyKey,
  }) => throw UnimplementedError();

  @override
  Future<ItineraryDetail> updateStops({
    required int itineraryId,
    required List<ItineraryStop> stops,
    required String idempotencyKey,
    Map<int, StopRemovalReason> removalReasons = const {},
    bool requireCurrentVersion = false,
  }) => throw UnimplementedError();
}

final class _LocationService implements DeviceLocationService {
  _LocationService([this._pending]);

  final Completer<DeviceLocation>? _pending;

  @override
  Future<DeviceLocation> getCurrentLocation() async =>
      _pending?.future ??
      const DeviceLocation(latitude: 16.0, longitude: 108.2);

  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.always;

  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.always;

  @override
  Future<bool> isLocationServiceEnabled() async => true;

  @override
  Future<bool> openAppSettings() async => true;

  @override
  Future<bool> openLocationSettings() async => true;
}

final class _PoiRepository implements PointOfInterestRepository {
  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async => const SelectablePoiSearchResult(items: [], totalCount: 0);
}

final class _RecordingPoiRepository implements PointOfInterestRepository {
  final excludeFoodAndDrink = <bool>[];
  final excludeAccommodation = <bool>[];
  final visitDates = <DateTime?>[];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    this.excludeFoodAndDrink.add(excludeFoodAndDrink);
    this.excludeAccommodation.add(excludeAccommodation);
    visitDates.add(visitDate);
    return const SelectablePoiSearchResult(items: [], totalCount: 0);
  }
}

final class _SinglePoiRepository implements PointOfInterestRepository {
  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async => const SelectablePoiSearchResult(
    items: [
      SelectablePoi(
        id: 1,
        name: 'Da Nang Beach',
        latitude: 16.0,
        longitude: 108.2,
        averageVisitDurationMinutes: 60,
        openingHoursKnown: true,
        hasShelter: false,
      ),
    ],
    totalCount: 1,
  );
}

final class _ScopedPoiRepository implements PointOfInterestRepository {
  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    if (latitude == null && longitude == null) {
      return const SelectablePoiSearchResult(
        items: [
          SelectablePoi(
            id: 1,
            name: 'POI in Scope A',
            latitude: 16.0,
            longitude: 108.2,
            averageVisitDurationMinutes: 60,
            openingHoursKnown: true,
            hasShelter: false,
          ),
        ],
        totalCount: 1,
      );
    }
    return const SelectablePoiSearchResult(
      items: [
        SelectablePoi(
          id: 2,
          name: 'POI in Scope B',
          latitude: 16.05,
          longitude: 108.25,
          averageVisitDurationMinutes: 60,
          openingHoursKnown: true,
          hasShelter: false,
        ),
      ],
      totalCount: 1,
    );
  }
}

final class _RecordingSearchParamsPoiRepository
    implements PointOfInterestRepository {
  final calls = <({double? latitude, double? longitude, int? radiusKm})>[];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    calls.add((latitude: latitude, longitude: longitude, radiusKm: radiusKm));
    return const SelectablePoiSearchResult(
      items: [
        SelectablePoi(
          id: 77,
          name: 'Distant Waterfall',
          address: 'Đèo Hải Vân',
          latitude: 16.05,
          longitude: 108.25,
          averageVisitDurationMinutes: 60,
          openingHoursKnown: true,
          hasShelter: false,
        ),
      ],
      totalCount: 1,
    );
  }
}

final class _HoursAwarePoiRepository implements PointOfInterestRepository {
  final queries = <String?>[];

  static const _catalog = [
    SelectablePoi(
      id: 301,
      name: 'Bảo tàng Chăm',
      categoryName: 'Bảo tàng',
      address: '02 Đường 2 Tháng 9, Hải Châu',
      latitude: 16.0608,
      longitude: 108.2236,
      averageVisitDurationMinutes: 60,
      openingHoursKnown: true,
      hasShelter: true,
      todayOpenTime: '07:00:00',
      todayCloseTime: '17:00:00',
      isClosedToday: false,
    ),
    SelectablePoi(
      id: 302,
      name: 'Chợ đêm Sơn Trà',
      categoryName: 'Chợ đêm',
      address: 'Mai Hắc Đế, Sơn Trà',
      latitude: 16.0616,
      longitude: 108.2314,
      averageVisitDurationMinutes: 60,
      openingHoursKnown: true,
      hasShelter: false,
      todayOpenTime: '18:00:00',
      todayCloseTime: '23:30:00',
      isClosedToday: false,
    ),
    SelectablePoi(
      id: 303,
      name: 'Địa điểm Đóng Cửa',
      categoryName: 'Di tích',
      address: 'Hội An, Quảng Nam',
      latitude: 15.8801,
      longitude: 108.3380,
      averageVisitDurationMinutes: 60,
      openingHoursKnown: true,
      hasShelter: false,
      todayOpenTime: null,
      todayCloseTime: null,
      isClosedToday: true,
    ),
  ];

  @override
  Future<SelectablePoiSearchResult> search({
    double? latitude,
    double? longitude,
    int? radiusKm,
    String? query,
    int page = 1,
    int pageSize = 50,
    bool excludeFoodAndDrink = false,
    bool excludeAccommodation = false,
    bool favoritesOnly = false,
    DateTime? visitDate,
  }) async {
    queries.add(query);
    final trimmed = (query ?? '').trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? _catalog
        : _catalog
              .where((p) => p.name.toLowerCase().contains(trimmed))
              .toList();
    return SelectablePoiSearchResult(
      items: filtered,
      totalCount: filtered.length,
    );
  }
}

final class _AddressRepository implements AddressSearchRepository {
  _AddressRepository({this.isAvailable = true, this.results = const []});

  @override
  final bool isAvailable;
  final List<AddressSuggestion> results;
  final queries = <String>[];
  final resolved = <String>[];

  @override
  Future<List<AddressCandidate>> suggest(
    String query, {
    DeviceLocation? near,
  }) async {
    queries.add(query);
    return [
      for (final place in results)
        AddressCandidate(
          id: place.name,
          name: place.name,
          fullAddress: place.fullAddress,
        ),
    ];
  }

  @override
  Future<AddressSuggestion> resolve(AddressCandidate candidate) async {
    resolved.add(candidate.id);
    return results.firstWhere((place) => place.name == candidate.id);
  }
}
