import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/commercial_services/domain/service_operations.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_operations_cubit.dart';
import 'package:trip_mate_mobile/features/commercial_services/presentation/service_operations_page.dart';

class FakeOps implements ServiceOperationsRepository {
  int reads = 0, writes = 0;
  bool fail = false;
  ServiceRecord? fixture;
  @override
  Future<ServiceRecord?> read(int id) async {
    reads++;
    return fixture ??
        ServiceRecord(
          id: id,
          version: 'v$reads',
          name: 'Vision',
          stage: 'Refund',
          actions: {'received', 'dispute'},
          security: 500000,
          deduction: 50000,
          issue: reads > 1 ? 'Refund' : null,
        );
  }

  @override
  Future<ServiceRecord> apply(
    int id,
    String version,
    String action,
    String note,
  ) async {
    writes++;
    if (fail) throw Exception();
    return ServiceRecord(
      id: id,
      version: 'next',
      name: 'Vision',
      stage: 'Closed',
      actions: {},
    );
  }
}

void main() {
  late FakeOps repo;
  late ServiceOperationsCubit cubit;
  setUp(() {
    repo = FakeOps();
    cubit = ServiceOperationsCubit(ServiceOperations(repo), 42);
  });
  tearDown(() => cubit.close());
  testWidgets('restaurant bill shows net due, no rental or security language', (
    tester,
  ) async {
    repo.fixture = const ServiceRecord(
      id: 42,
      name: 'Bàn tối',
      version: 'v1',
      category: 'Restaurant',
      stage: 'Bill',
      actions: {'agree'},
      paid: 100000,
      bill: 300000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceOperationsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cọc bảo đảm'), findsNothing);
    expect(find.text('Tổng hóa đơn'), findsOneWidget);
    await tester.tap(find.text('Đồng ý hóa đơn'));
    await tester.pumpAndSettle();
    expect(find.textContaining('200.000 ₫'), findsWidgets);
    expect(find.textContaining('Trừ vào cọc'), findsNothing);
  });
  testWidgets('hotel handover shows guests and actual deposit separately', (
    tester,
  ) async {
    repo.fixture = const ServiceRecord(
      id: 42,
      name: 'Phòng đôi',
      version: 'v1',
      category: 'Hotel',
      stage: 'Receipt',
      actions: {'receive'},
      guests: 3,
      security: 300000,
      collected: 500000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceOperationsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 khách lưu trú'), findsOneWidget);
    await tester.tap(find.text('Tôi đã nhận phòng'));
    await tester.pumpAndSettle();
    expect(find.textContaining('500.000 ₫ và cọc 300.000 ₫'), findsOneWidget);
    expect(find.textContaining('nhận xe'), findsNothing);
  });
  testWidgets('show excess and extension before agreeing to settle', (
    tester,
  ) async {
    repo.fixture = const ServiceRecord(
      id: 42,
      version: 'v1',
      name: 'Xe',
      stage: 'Condition',
      actions: {'agree'},
      security: 100000,
      deduction: 100000,
      bill: 150000,
      added: 20000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceOperationsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('70.000 ₫'), findsOneWidget);
    final agree = find.text('Đồng ý quyết toán');
    await tester.ensureVisible(agree);
    await tester.pumpAndSettle();
    await tester.tap(agree);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('70.000 ₫'),
      ),
      findsOneWidget,
    );
    expect(repo.writes, 0);
  });
  testWidgets('do not show the collected rent as still payable on receipt', (
    tester,
  ) async {
    repo.fixture = const ServiceRecord(
      id: 42,
      version: 'v1',
      name: 'Xe',
      stage: 'Receipt',
      actions: {'receive'},
      balance: 200000,
      collected: 200000,
      security: 500000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit,
          child: const ServiceOperationsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('200.000 ₫'), findsOneWidget);
    expect(find.text('Đã thu tại chỗ (chưa gồm cọc)'), findsOneWidget);
    await tester.tap(find.text('Tôi đã nhận xe'));
    await tester.pumpAndSettle();
    expect(find.textContaining('200.000 ₫ và cọc 500.000 ₫'), findsOneWidget);
  });
  test(
    'duplicate taps send one command, old version and unauthorized actions are ignored',
    () async {
      await cubit.load();
      await cubit.submit('v1', 'collect', '');
      await cubit.submit('old', 'received', '');
      await cubit.submit('v1', 'dispute', '  ');
      expect(repo.writes, 0);
      await Future.wait([
        cubit.submit('v1', 'received', ''),
        cubit.submit('v1', 'received', ''),
      ]);
      expect(repo.writes, 1);
      expect(cubit.state.record?.stage, 'Closed');
    },
  );
  test(
    'uncertain write reloads without replaying and blocks action during dispute',
    () async {
      repo.fail = true;
      await cubit.load();
      await cubit.submit('v1', 'dispute', 'Chưa nhận được cọc');
      expect(repo.reads, 2);
      expect(repo.writes, 1);
      expect(cubit.state.record?.issue, 'Refund');
      expect(cubit.state.message, isNotNull);
      await cubit.submit('v2', 'received', '');
      expect(repo.writes, 1);
    },
  );
  testWidgets(
    'small screen dispute requires a note, hides confirmation while staff reviews',
    (tester) async {
      tester.view.physicalSize = const Size(340, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      repo.fail = true;
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const ServiceOperationsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final button = find.text('Phản đối biên bản');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'Chưa nhận lại cọc');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(repo.writes, 1);
      expect(find.text('Đang chờ nhân viên xử lý'), findsOneWidget);
      expect(find.text('Tôi đã nhận lại cọc'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'refund stays unconfirmed until traveler confirms and sees server result',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: BlocProvider.value(
            value: cubit,
            child: const ServiceOperationsPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('450.000 ₫'), findsOneWidget);
      final button = find.text('Tôi đã nhận lại cọc');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(repo.writes, 0);
      await tester.tap(find.text('Xác nhận'));
      await tester.pumpAndSettle();
      expect(repo.writes, 1);
      expect(find.text('Đã hoàn tất'), findsOneWidget);
    },
  );
}
