import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:trip_mate_mobile/features/messaging/domain/messaging.dart';
import 'package:trip_mate_mobile/features/messaging/presentation/widgets/group_card_editor.dart';

ChatMessage poll() => ChatMessage(
  id: 1,
  thread: const ChatThreadRef(kind: ChatKind.group, id: 1),
  senderUserId: 42,
  senderName: 'Host',
  type: ChatMessageType.poll,
  content: 'Đi đâu?',
  createdAtUtc: DateTime.utc(2026),
  metadata: ChatMetadata(title: 'Đi đâu?', pollOptions: ['Biển', 'Núi']),
  groupState: ChatGroupState(
    readByCount: 0,
    isReadByMe: false,
    presentCount: 0,
    isPresentByMe: false,
    paidUserIds: [],
    pollVoteCounts: {0: 1},
  ),
);
void main() {
  testWidgets(
    'preserves voted choices and appends a new choice without losing the form after failure',
    (tester) async {
      ChatMetadata? submitted;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GroupCardEditor(
              message: poll(),
              onSave: (_, metadata) async {
                submitted = metadata;
                return false;
              },
            ),
          ),
        ),
      );
      final fields = tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .toList();
      expect(fields.take(3).every((f) => f.enabled == false), isTrue);
      await tester.tap(find.text('Thêm lựa chọn'));
      await tester.pump();
      await tester.enterText(find.byType(TextFormField).last, 'Thành phố');
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pump();
      expect(submitted?.pollOptions, ['Biển', 'Núi', 'Thành phố']);
      expect(find.text('Thành phố'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets(
    'money and bank account exclude letters and invalid money is described',
    (tester) async {
      final message = ChatMessage(
        id: 2,
        thread: const ChatThreadRef(kind: ChatKind.group, id: 1),
        senderUserId: 42,
        senderName: 'Host',
        type: ChatMessageType.splitBill,
        content: 'Bữa ăn',
        createdAtUtc: DateTime.utc(2026),
        metadata: ChatMetadata(
          title: 'Bữa ăn',
          totalAmountVnd: 100,
          bankCode: 'VCB',
          accountNumber: '1234567890',
          accountName: 'Host',
          shares: const [
            ChatExpenseShare(userId: 42, displayName: 'Host', amountVnd: 100),
          ],
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GroupCardEditor(
              message: message,
              onSave: (_, _) async => false,
            ),
          ),
        ),
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'abc');
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        isEmpty,
      );
      await tester.ensureVisible(find.text('Lưu thay đổi'));
      await tester.tap(find.text('Lưu thay đổi'));
      await tester.pump();
      expect(find.text('Nhập số tiền nguyên dương hợp lệ.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
