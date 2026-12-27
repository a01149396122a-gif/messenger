// فشل الحذف: سبب مفهوم + زرار «حاول تاني» حقيقي + 429 = «استنى شوية».
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

class _DeleteFailsRepo extends FakeRepository {
  _DeleteFailsRepo({
    required super.chats,
    required super.messages,
    required this.error,
  });

  final Object error;

  @override
  Future<void> deleteMessage({
    required String chatId,
    required String messageId,
  }) async {
    calls.add('deleteMessage:$messageId');
    throw error;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  FakeRepository repoWith(Object error) => _DeleteFailsRepo(
        chats: <ChatSummary>[directChat()],
        messages: <String, List<ChatMessage>>{
          'chat-1': <ChatMessage>[
            message(
              id: 'm2',
              chatId: 'chat-1',
              seq: 2,
              senderId: 'me',
              content: 'ردي أنا',
              createdAt: DateTime.now(),
            ),
          ],
        },
        error: error,
      );

  Future<void> deleteAndFail(WidgetTester tester, FakeRepository repo) async {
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
    await tester.longPress(find.text('ردي أنا').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.delete_sweep_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف للجميع'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
  }

  testWidgets('حد السرعة (٤٢٩): «استنى» + زرار «حاول تاني» بيعيد العملية',
      (WidgetTester tester) async {
    final FakeRepository repo = repoWith(
      PostgrestException(message: 'Too many requests', code: '429'),
    );
    await deleteAndFail(tester, repo);

    expect(find.textContaining('استنى'), findsWidgets,
        reason: '429 = استنى شوية، مش «حصل خطأ غير متوقع»');
    expect(find.text('حاول تاني'), findsOneWidget,
        reason: 'الزرار لازم يبقى موجود كإجراء مش نص');
    expect(find.text('ردي أنا'), findsWidgets, reason: 'الصف رجع مكانه');

    final int before = repo.calls.where((String c) => c.startsWith('deleteMessage')).length;
    await tester.tap(find.text('حاول تاني'));
    await tester.pumpAndSettle();
    expect(
      repo.calls.where((String c) => c.startsWith('deleteMessage')).length,
      before + 1,
      reason: 'الزرار بيعيد نفس النداء فعلًا',
    );
  });

  testWidgets('مفيش نت: رسالة الشبكة مختلفة عن رسالة الصلاحية',
      (WidgetTester tester) async {
    final FakeRepository offline = repoWith(const SocketException('offline'));
    await deleteAndFail(tester, offline);
    expect(find.textContaining('نت'), findsWidgets,
        reason: 'فشل الشبكة بيتقال إن السبب الشبكة');
    expect(find.text('حاول تاني'), findsOneWidget);
  });
}
