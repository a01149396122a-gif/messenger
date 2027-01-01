// «معلومات المحادثة» من قائمة ⋮: كان بياخد شاشة عامة للجروب (من غير أعضاء
// ومن غير «إضافة عضو»)، والشاشة الكاملة بتيجي من الضغط على اسم المجموعة بس.
// النتيجة: المستخدم يدوّر على «إضافة عضو» في المكان الغلط.
//
// المطلوب: للجروبات الاتنين يوصلوا لنفس الشاشة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_info_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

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

Future<void> _openInfoFromMenu(WidgetTester tester, ChatSummary chat) async {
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
  await tester.tap(find.byTooltip('خيارات المحادثة').first);
  await _settle(tester);
  // البند بيقول «معلومات المجموعة» في الجروب و«معلومات جهة الاتصال» في
  // الفردية — الـhelper كان بيدوس على التاني في الحالتين.
  await tester.tap(find.text(
      chat.isGroup ? 'معلومات المجموعة' : 'معلومات جهة الاتصال'));
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('جروب: ⋮ ← معلومات بتفتح شاشة معلومات المجموعة الكاملة',
      (WidgetTester tester) async {
    await _openInfoFromMenu(tester, groupChat());
    expect(find.byType(GroupInfoScreen), findsOneWidget,
        reason: 'الجروب فتح الشاشة العامة اللي مفيهاش أعضاء');
    expect(find.byType(ChatInfoScreen), findsNothing);
    // الدليل اللي يهم المستخدم: زرار «إضافة» موجود.
    expect(find.text('إضافة'), findsOneWidget,
        reason: 'مفيش «إضافة عضو» في الشاشة اللي وصلها من القائمة');
  });

  testWidgets('فردي: ⋮ ← معلومات بتفتح معلومات المحادثة زي الأول',
      (WidgetTester tester) async {
    await _openInfoFromMenu(tester, directChat());
    expect(find.byType(ChatInfoScreen), findsOneWidget);
    expect(find.byType(GroupInfoScreen), findsNothing);
  });
}
