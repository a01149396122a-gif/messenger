// ترتيب فتح الشات: استعلام الرسايل لازم يطلع قبل قراءات الحالة الثانوية
// (الأعلام، التفاعلات، آخر ظهور، المثبت، المحظورين...)، لأن كلها بتتنافس
// على نفس الاتصال. قبل التعديل كانت التمانية بتطلع في `initState` — يعني
// قبل الاستعلام نفسه.
//
// بيتشغل بـ: flutter test test/chat_open_order_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('استعلام الرسايل بيطلع قبل قراءات الحالة الثانوية',
      (tester) async {
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );

    await tester.pumpWidget(_app(repo, directChat()));
    await tester.pumpAndSettle();

    final int messages = repo.calls.indexOf('watchMessages');
    expect(messages, greaterThanOrEqualTo(0),
        reason: 'استعلام الرسايل ما اتنفذش خالص');

    // قراءات ثانوية بتتسجل في الـfake: الأعلام، التفاعلات، آخر ظهور.
    for (final String call in <String>['loadChatFlags', 'loadReactions']) {
      final int i = repo.calls.indexOf(call);
      expect(i, greaterThanOrEqualTo(0), reason: '$call ماتنفذش خالص');
      expect(i, greaterThan(messages),
          reason: '$call طلع قبل استعلام الرسايل');
    }
    final int presence =
        repo.calls.indexWhere((c) => c.startsWith('lastSeenOf'));
    expect(presence, greaterThanOrEqualTo(0),
        reason: 'سؤال آخر ظهور ماتنفذش خالص');
    expect(presence, greaterThan(messages),
        reason: 'سؤال آخر ظهور طلع قبل استعلام الرسايل');
  });
}
