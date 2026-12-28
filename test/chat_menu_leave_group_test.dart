import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «مغادرة المجموعة» في قايمة المحادثة (⋮).
///
/// كان فيه `case 'leave'` في معالج القايمة بس **مفيش بند بيروحله**، فالطريق
/// الوحيد للخروج كان معلومات المجموعة ← الإعدادات ← مغادرة.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<FakeRepository> open(WidgetTester tester, ChatSummary chat) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{
        chat.id: <ChatMessage>[
          message(id: 'm1', chatId: chat.id, seq: 1, content: 'أهلاً'),
        ],
      },
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: chat,
    )));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 6));
    await _settle(tester);
    final Finder hint = find.text('فهمت');
    if (hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await _settle(tester);
    }
    return repo;
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byTooltip('خيارات المحادثة').first);
    await _settle(tester);
  }

  testWidgets('مجموعة: البند موجود، والضغط بينادي leaveChat مرة واحدة', (tester) async {
    final ChatSummary group = groupChat();
    final FakeRepository repo = await open(tester, group);
    await openMenu(tester);

    final Finder item = find.text('مغادرة المجموعة');
    expect(item, findsOneWidget, reason: 'البند لازم يبان في قايمة المجموعة');

    await tester.tap(item);
    await _settle(tester);
    // حوار التأكيد.
    expect(find.text('تخرج من المجموعة؟'), findsOneWidget);
    await tester.tap(find.text('خروج'));
    await _settle(tester);

    expect(repo.calls.where((String c) => c.startsWith('leaveChat')).length, 1,
        reason: 'نداء واحد بس بعد التأكيد');
  });

  testWidgets('محادثة فردية: مفيش «مغادرة المجموعة»', (tester) async {
    await open(tester, directChat());
    await openMenu(tester);
    expect(find.text('مغادرة المجموعة'), findsNothing);
    // وبند الحظر موجود زي ما هو.
    expect(find.text('حظر'), findsOneWidget);
  });

  testWidgets('البنود القديمة بنفس الترتيب', (tester) async {
    await open(tester, groupChat());
    await openMenu(tester);
    // البنود الأساسية موجودة، ومغادرة المجموعة قبل «مسح الدردشة».
    final double leave = tester.getTopLeft(find.text('مغادرة المجموعة')).dy;
    final double clear = tester.getTopLeft(find.text('مسح الدردشة')).dy;
    expect(leave, lessThan(clear));
    expect(find.text('بحث'), findsWidgets);
    expect(find.text('تصدير الدردشة'), findsOneWidget);
  });

  testWidgets('بعد المغادرة: البند مش موجود في القايمة', (tester) async {
    await open(tester, groupChat());
    await openMenu(tester);
    await tester.tap(find.text('مغادرة المجموعة'));
    await _settle(tester);
    await tester.tap(find.text('خروج'));
    await _settle(tester);

    await openMenu(tester);
    expect(find.text('مغادرة المجموعة'), findsNothing,
        reason: 'مجموعة خرجت منها خلاص — البند بيفتح حوار مغادرة تاني بلا معنى');
  });
}
