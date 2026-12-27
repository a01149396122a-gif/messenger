// التحويل: فشل تحميل المحادثات لازم يقول السبب + زرار «حاول تاني»،
// وحد السرعة «استنى» مش بانر خطأ عام.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

class _ChatsFailRepo extends FakeRepository {
  _ChatsFailRepo({
    required super.chats,
    required super.messages,
    required this.error,
  });

  final Object error;

  @override
  Future<List<ChatSummary>> loadChats({int offset = 0, int limit = 50}) async {
    calls.add('loadChats:$limit');
    throw error;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> forward(WidgetTester tester, FakeRepository repo) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
    await tester.longPress(find.text('رسالة تتحول').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.forward_outlined));
    await tester.pumpAndSettle();
  }

  FakeRepository repoWith(Object error) => _ChatsFailRepo(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm1',
              chatId: 'chat-1',
              seq: 1,
              senderId: 'me',
              content: 'رسالة تتحول',
              createdAt: DateTime.now(),
            ),
          ],
        },
        error: error,
      );

  testWidgets('حد سرعة على تحميل المحادثات: «استنى» + «حاول تاني» بيعيد',
      (WidgetTester tester) async {
    final FakeRepository repo = repoWith(
      PostgrestException(message: 'rate limit', code: '53400'),
    );
    await forward(tester, repo);
    expect(find.textContaining('استنى'), findsWidgets,
        reason: 'حد السرعة بيتقال «استنى» مش «حصل خطأ غير متوقع»');
    expect(find.text('حاول تاني'), findsOneWidget);

    final int before =
        repo.calls.where((String c) => c.startsWith('loadChats')).length;
    await tester.tap(find.text('حاول تاني'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('loadChats')).length,
      before + 1,
      reason: 'الزرار بيعيد محاولة التحويل',
    );
  });
}
