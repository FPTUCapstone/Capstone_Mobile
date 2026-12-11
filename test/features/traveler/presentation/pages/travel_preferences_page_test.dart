import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/app/theme/app_theme.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preference_options.dart';
import 'package:trip_mate_mobile/features/traveler/domain/entities/travel_preferences.dart';
import 'package:trip_mate_mobile/features/traveler/domain/repositories/travel_preferences_repository.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/cubit/travel_preferences_cubit.dart';
import 'package:trip_mate_mobile/features/traveler/presentation/pages/travel_preferences_page.dart';

final class _FakeTravelPreferencesRepository
    implements TravelPreferencesRepository {
  _FakeTravelPreferencesRepository({
    required this.options,
    required this.preferences,
  });

  final TravelPreferenceOptions options;
  TravelPreferences preferences;

  @override
  Future<TravelPreferenceOptions> getOptions() async => options;

  @override
  Future<TravelPreferences> getPreferences() async => preferences;

  @override
  Future<TravelPreferences> updatePreferences(TravelPreferences updated) async {
    preferences = updated;
    return updated;
  }
}

const _largeOptions = TravelPreferenceOptions(
  interests: [
    InterestOption(key: 'culture', source: 'Tag', label: 'Văn hóa'),
    InterestOption(key: 'heritage', source: 'Tag', label: 'Di sản'),
    InterestOption(key: 'history', source: 'Tag', label: 'Lịch sử'),
    InterestOption(key: 'museum', source: 'Tag', label: 'Bảo tàng'),
    InterestOption(key: 'architecture', source: 'Tag', label: 'Kiến trúc'),
    InterestOption(key: 'Tâm linh', source: 'Tag', label: 'Tâm linh'),
    InterestOption(key: 'Nghệ thuật', source: 'Tag', label: 'Nghệ thuật'),
    InterestOption(key: 'beach', source: 'Tag', label: 'Biển'),
    InterestOption(key: 'nature', source: 'Tag', label: 'Thiên nhiên'),
    InterestOption(key: 'Ngắm cảnh', source: 'Tag', label: 'Ngắm cảnh'),
    InterestOption(key: 'culinary', source: 'Tag', label: 'Ẩm thực'),
    InterestOption(key: 'adventure', source: 'Tag', label: 'Phiêu lưu'),
    InterestOption(key: 'Giải trí', source: 'Tag', label: 'Giải trí'),
    InterestOption(key: 'photography', source: 'Tag', label: 'Chụp ảnh'),
    InterestOption(key: 'relaxation', source: 'Tag', label: 'Thư giãn'),
    InterestOption(key: 'shopping', source: 'Tag', label: 'Mua sắm'),
    InterestOption(key: 'Về đêm', source: 'Tag', label: 'Về đêm'),
  ],
  preferredTransportModes: ['Walking', 'Motorbike'],
  travelPaces: ['Relaxed', 'Moderate'],
  foodPreferences: ['NoRestriction', 'Vegetarian'],
  riskTolerances: ['Low', 'Medium'],
);

void main() {
  testWidgets(
    'renders grouped interests, counter, selected tray, search, and clear all',
    (tester) async {
      tester.view.physicalSize = const Size(430, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final repo = _FakeTravelPreferencesRepository(
        options: _largeOptions,
        preferences: const TravelPreferences(
          interests: ['culture'],
          preferredTransportMode: null,
          travelPace: null,
          riskTolerance: null,
          foodPreferences: [],
        ),
      );
      final cubit = TravelPreferencesCubit(repo);
      await cubit.load();
      addTearDown(cubit.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: BlocProvider<TravelPreferencesCubit>.value(
            value: cubit,
            child: const TravelPreferencesPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Counter badge and Selected Summary Tray
      expect(find.text('1 / 10'), findsOneWidget);
      expect(find.text('Đang chọn (1)'), findsOneWidget);

      // Category filter chips filter groups
      final natureTab = find.widgetWithText(ChoiceChip, 'Thiên nhiên & Biển');
      await tester.ensureVisible(natureTab);
      await tester.tap(natureTab);
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Biển'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Ẩm thực'), findsNothing);

      // Switch back to All and search without diacritics
      final allTab = find.widgetWithText(ChoiceChip, 'Tất cả (17)');
      await tester.ensureVisible(allTab);
      await tester.tap(allTab);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'am thuc');
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Ẩm thực'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'Biển'), findsNothing);

      // Empty search state offers reset button
      await tester.enterText(find.byType(TextField), 'khong-ton-tai');
      await tester.pumpAndSettle();
      expect(find.text('Không tìm thấy sở thích phù hợp.'), findsOneWidget);
      await tester.ensureVisible(find.text('Xóa từ khóa'));
      await tester.tap(find.text('Xóa từ khóa'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(FilterChip, 'Biển'), findsOneWidget);

      // Clear all selected interests from summary tray triggers Undo bar
      await tester.ensureVisible(find.text('Bỏ chọn hết'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bỏ chọn hết'));
      await tester.pumpAndSettle();
      expect(find.text('0 / 10'), findsOneWidget);
      expect(find.text('Đang chọn (1)'), findsNothing);
      expect(find.text('Hoàn tác'), findsOneWidget);

      // Undo restores cleared interests and clears dirty back to clean
      await tester.tap(find.text('Hoàn tác'));
      await tester.pumpAndSettle();
      expect(find.text('1 / 10'), findsOneWidget);
      expect(find.text('Đang chọn (1)'), findsOneWidget);

      // Changing a segmented control enables Save and shows dynamic description
      await tester.scrollUntilVisible(
        find.text('Thư thả'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thư thả'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Thư thả: Ít điểm dừng mỗi ngày, nhiều thời gian nghỉ ngơi và tận hưởng.',
        ),
        findsOneWidget,
      );
      expect(find.text('Lưu sở thích'), findsOneWidget);

      // Save succeeds and shows pinned post-save shortcuts
      await tester.tap(find.text('Lưu sở thích'));
      await tester.pumpAndSettle();
      expect(find.text('Đã lưu sở thích!'), findsOneWidget);
      expect(find.text('Xem tour →'), findsOneWidget);
    },
  );
}
