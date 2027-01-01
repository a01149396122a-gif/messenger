// عطل: فقاعات الميديا (صورة/فيديو/ملف) فضلت ✓ واحدة رمادية بينما فقاعات
// النص في نفس الشات بقت ✓✓ زرقاء بنفس سقف القراءة.
//
// الإصلاح القديم كان `setState(() {})` في `_applyCeilings` — بيشتغل، بس
// بيدفع تمن إعادة بناء الشات كله (الهيدر + القايمة + الكومبوزر) مع كل إيصال
// قراءة/تسليم. الإصلاح الحالي: `_tick` نفسه بيسمع `_ceilings` في
// `ValueListenableBuilder`، فكل فقاعة بتبني تكها بس.
//
// الحارس ده بيثبت الاتنين مع بعض: التكات بتتحدّث، وعدد بناء الشات ما بيزيدش.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('سقف القراءة بيتحرك: التكات بتتحدّث من غير إعادة بناء الشات',
      (WidgetTester tester) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, senderId: 'me'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, senderId: 'me'),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // قبل: ولا واحدة منهم ✓✓
    expect(
      find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 2),
      findsNothing,
    );

    ChatScreen.debugBuildCount = 0;
    final State<ChatScreen> state =
        tester.state<State<ChatScreen>>(find.byType(ChatScreen));
    (state as dynamic).debugApplyReceipt(2);
    await tester.pump();

    expect(
      find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 2),
      findsNWidgets(2),
      reason: 'التكات ما اتحوّلتش لـ✓✓ — مسار التحديث مش متوصل بالسقف',
    );
    expect(
      ChatScreen.debugBuildCount,
      0,
      reason: 'السقف اتحرك وعمل ${ChatScreen.debugBuildCount} إعادة بناء '
          'للشات كله — المفروض التك هو اللي يتبني',
    );
  });

  testWidgets('فقاعة ميديا: تكها بيتحوّل لـ✓✓ من غير إعادة بناء الشات',
      (WidgetTester tester) async {
    // العطل الأصلي اللي الحارس ده اتعمل عشانه: فقاعات الميديا (صورة/فيديو/
    // ملف) فضلت ✓ واحدة رمادية بينما فقاعات النص بقت ✓✓ بنفس السقف.
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, senderId: 'me'),
          ChatMessage(
            id: 'img1',
            chatId: 'chat-1',
            seq: 2,
            senderId: 'me',
            content: '',
            type: 'image',
            createdAt: DateTime(2026, 12, 20, 10, 30),
            metadata: const <String, dynamic>{
              'path': 'chat/a.jpg',
              'size': 1000,
              'w': 100,
              'h': 100,
            },
          ),
        ],
      },
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    // مش pumpAndSettle: فقاعة الميديا فيها مؤشر تحميل مش بيسكن.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 2),
      findsNothing,
    );

    ChatScreen.debugBuildCount = 0;
    final State<ChatScreen> state =
        tester.state<State<ChatScreen>>(find.byType(ChatScreen));
    // ignore: avoid_dynamic_calls
    (state as dynamic).debugApplyReceipt(2);
    await tester.pump();

    expect(
      find.byWidgetPredicate((Widget w) => w is TickMark && w.count == 2),
      findsNWidgets(2),
      reason: 'تك فقاعة الميديا ما اتحوّلش — ده العطل الأصلي',
    );
    expect(ChatScreen.debugBuildCount, 0);
  });
}
