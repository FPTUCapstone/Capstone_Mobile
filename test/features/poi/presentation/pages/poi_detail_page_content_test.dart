import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/poi/data/models/poi_detail_model.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/paged_poi_result.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_detail.dart';
import 'package:trip_mate_mobile/features/poi/domain/entities/poi_query.dart';
import 'package:trip_mate_mobile/features/poi/domain/repositories/poi_repository.dart';
import 'package:trip_mate_mobile/features/poi/domain/usecases/get_poi_detail_use_case.dart';
import 'package:trip_mate_mobile/features/poi/presentation/cubit/poi_detail_cubit.dart';
import 'package:trip_mate_mobile/features/poi/presentation/pages/poi_detail_page.dart';

/// Production responses of 20/12/2026 (after the curated seed migration).
Map<String, Object?> _fixture(int id) =>
    jsonDecode(
          File(
            'test/fixtures/poi/poi_${id}_production_20261220.json',
          ).readAsStringSync(),
        )
        as Map<String, Object?>;

class _FixtureRepository implements PoiRepository {
  _FixtureRepository(this.json);

  final Map<String, Object?> json;

  @override
  Future<PoiDetail> getPoiDetail(int id) async =>
      PoiDetailModel.fromJson(json, now: DateTime.utc(2026, 12, 21)).toEntity();

  @override
  Future<PagedPoiResult> getPois(PoiQuery query) => throw UnimplementedError();
}

Future<List<Uri>> _pumpDetail(
  WidgetTester tester,
  Map<String, Object?> json,
) async {
  final launched = <Uri>[];
  final cubit = PoiDetailCubit(GetPoiDetailUseCase(_FixtureRepository(json)));
  addTearDown(cubit.close);
  await cubit.load('${json['id']}');
  await tester.pumpWidget(
    MaterialApp(
      home: BlocProvider.value(
        value: cubit,
        child: PoiDetailPage(
          launchLink: (uri) async {
            launched.add(uri);
            return true;
          },
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return launched;
}

Future<void> _show(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    250,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'shows the seeded tips, sourced guide and contact of the Chăm museum',
    (tester) async {
      final launched = await _pumpDetail(tester, _fixture(1));

      await _show(tester, find.text('Mẹo tham quan'));
      expect(
        find.textContaining('Mở cửa 07:00–17:00 mỗi ngày'),
        findsOneWidget,
      );

      await _show(tester, find.text('Thông tin tham quan'));
      await _show(tester, find.text('Vé thông thường · 60.000 đ/người'));
      await _show(tester, find.text('Kiểm tra ngày 19/12/2026'));

      final call = find.text('0236 3574 801');
      await _show(tester, call);
      await tester.tap(call);
      await _show(tester, find.text('chammuseum.vn'));
      await tester.tap(find.text('chammuseum.vn'));
      await tester.pump();

      expect(launched, [
        Uri(scheme: 'tel', path: '02363574801'),
        Uri.parse('https://chammuseum.vn/'),
      ]);
      expect(find.text('Phố cổ Hội An'), findsNothing);
    },
  );

  testWidgets(
    'shows the Chùa Cầu guide without a contact card or old-town notice',
    (tester) async {
      await _pumpDetail(tester, _fixture(356));

      await _show(tester, find.text('Thông tin tham quan'));
      expect(find.text('Liên hệ'), findsNothing);
      // Removed with live guidance (21/12/2026 decision).
      expect(find.textContaining('hạn chế xe máy và ô tô'), findsNothing);
    },
  );

  testWidgets('marks estimated opening hours (UC-52 batch C)', (tester) async {
    final json = _fixture(356)..['openingHoursStatus'] = 'Estimated';
    await _pumpDetail(tester, json);

    final label = find.textContaining('Giờ mở cửa ước tính');
    await _show(tester, label);
    expect(label, findsOneWidget);
  });

  testWidgets('published opening hours carry no estimate label', (
    tester,
  ) async {
    await _pumpDetail(tester, _fixture(356));

    await _show(tester, find.text('Giờ mở cửa'));
    expect(find.textContaining('Giờ mở cửa ước tính'), findsNothing);
  });

  testWidgets(
    'shows the lunch break, the break state and special days (UC-52 batch D)',
    (tester) async {
      final json = _fixture(356)
        ..['isOpenNow'] = false
        ..['isOnBreakNow'] = true
        ..['openingHours'] = [
          for (var day = 0; day < 7; day++)
            {
              'dayOfWeek': day,
              'openTime': '07:30:00',
              'closeTime': '17:00:00',
              'isClosed': false,
            },
        ]
        ..['openingBreaks'] = [
          for (var day = 0; day < 7; day++)
            {
              'dayOfWeek': day,
              'breakStart': '11:30:00',
              'breakEnd': '13:30:00',
            },
        ]
        ..['upcomingOpeningExceptions'] = [
          {'date': '2027-02-06', 'isClosed': true, 'note': 'Tết'},
        ];
      await _pumpDetail(tester, json);

      expect(find.text('Đang nghỉ trưa'), findsWidgets);
      final special = find.text('06/02/2027: Đóng cửa · Tết');
      await _show(tester, special);
      expect(special, findsOneWidget);
      expect(find.text('07:30 – 11:30, 13:30 – 17:00'), findsWidgets);
    },
  );

  testWidgets('labels tags as keywords, not as the guide highlights', (
    tester,
  ) async {
    final json = _fixture(356)
      ..['tags'] = [
        {'id': 9, 'name': 'Di sản UNESCO'},
      ];
    await _pumpDetail(tester, json);

    await _show(tester, find.text('Từ khoá'));
    expect(find.text('Di sản UNESCO'), findsOneWidget);
  });

  testWidgets(
    'a place without guide, tips or contact shows none of those cards',
    (tester) async {
      final json = _fixture(1)
        ..['guide'] = null
        ..['visitTips'] = null
        ..['phoneNumber'] = null
        ..['websiteUrl'] = null;
      await _pumpDetail(tester, json);

      await _show(tester, find.text('Vị trí'));
      expect(find.text('Mẹo tham quan'), findsNothing);
      expect(find.text('Thông tin tham quan'), findsNothing);
      expect(find.text('Liên hệ'), findsNothing);
    },
  );

  testWidgets('copies the address for a driver and opens the full map', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await _pumpDetail(tester, _fixture(356));

    await _show(tester, find.text('Sao chép địa chỉ'));
    await tester.tap(find.text('Sao chép địa chỉ'));
    await tester.pump();
    expect(copied, [
      'Đường Nguyễn Thị Minh Khai, Phường Minh An, Hội An, Quảng Nam',
    ]);
    expect(find.text('Đã sao chép địa chỉ.'), findsOneWidget);

    await tester.tap(find.text('Xem trên bản đồ'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đóng bản đồ'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('poi-location-map-placeholder')),
      findsNWidgets(2),
    );
    await tester.tap(find.byTooltip('Đóng bản đồ'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Đóng bản đồ'), findsNothing);
  });
}
