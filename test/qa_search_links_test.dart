// فلتر «روابط» في بحث المحادثة: الرسالة اللي فيها URL بس.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';

ChatMessage _msg({
  required String id,
  required int seq,
  required String content,
  String type = 'text',
  DateTime? deletedAt,
}) =>
    ChatMessage(
      id: id,
      chatId: 'c1',
      seq: seq,
      senderId: 'friend',
      content: content,
      type: type,
      createdAt: DateTime.now().subtract(Duration(minutes: seq)),
      deletedAt: deletedAt,
    );

List<ChatMessage> _all() => <ChatMessage>[
      _msg(id: 'a', seq: 5, content: 'شوف اللينك ده https://example.com/x'),
      _msg(id: 'b', seq: 4, content: 'www.example.org/article'),
      _msg(id: 'c', seq: 3, content: 'كلام عادي من غير لينكات'),
      _msg(id: 'd', seq: 2, content: 'صورة', type: 'image'),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('L1 فلتر الروابط بيرجّع اللي فيه URL بس', () {
    final out = ChatSearchFilter.apply(
      _all(),
      const ChatSearchFilter(type: 'link'),
    );
    expect(out.map((ChatMessage m) => m.id).toList(), <String>['a', 'b']);
  });

  test('L2 «نص» مابيشيلش الروابط — الرابط رسالة نصية', () {
    final out = ChatSearchFilter.apply(
      _all(),
      const ChatSearchFilter(type: 'text'),
    );
    expect(out.map((ChatMessage m) => m.id).toList(), <String>['a', 'b', 'c']);
  });

  test('L3 الرسالة المحذوفة مش نتيجة حتى لو فيها رابط', () {
    final deleted = _msg(
      id: 'z',
      seq: 9,
      content: 'https://x.y',
      deletedAt: DateTime.now(),
    );
    expect(ChatSearchFilter.hasLink(deleted), isFalse);
  });

  testWidgets('L4 شريحة «روابط» موجودة وبتبعث النوع الصح',
      (WidgetTester tester) async {
    String? picked;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ChatSearchFilters(
          type: null,
          days: null,
          senderId: null,
          senders: const <String, String>{},
          onType: (String? t) => picked = t,
          onDays: (_) {},
          onSender: (_) {},
          onShowAll: () {},
        ),
      ),
    ));
    expect(find.text('روابط'), findsOneWidget);
    await tester.tap(find.text('روابط'));
    await tester.pumpAndSettle();
    expect(picked, 'link');
  });
}
