import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// ورقة المرفقات: بوتوم شيت فيها «الصور ومقاطع الفيديو / مستند / الكاميرا /
/// مقطع صوتي» (attach_sheet.dart) — زي واتساب، مش شرائح فوق الكومبوزر.
///
/// الملف ده كان بيحرس التصميم القديم (شرائح فوق الكومبوزر + BottomSheet
/// findsNothing). التصميم ده اتشال وبقى الشيت هو الصح، فالتستات اتعادت على
/// الشيت. اللقطتين القديمتين (attach_chips / attach_chips_hint) كانوا
/// بيصوّروا التصميم اللي اتشال، فاتشالوا مع صورهم.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openChat(WidgetTester tester, {bool dismissHint = true}) async {
    final FakeRepository repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'أهلاً'),
        ],
      },
    );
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
    // ١) سنيك-بار «مفيش نت» بيقعد فوق الكومبوزر — بنستناه يروح.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    // ٢) تلميح «اضغط مطوّلًا على المايك عشان تسجل» بيقعد فوق الكومبوزر كمان
    // وبياكل اللمس — بنقفله بـ«فهمت» زي المستخدم.
    final Finder hint = find.text('فهمت');
    if (dismissHint && hint.evaluate().isNotEmpty) {
      await tester.tap(hint.first);
      await tester.pumpAndSettle();
    }
  }

  testWidgets('زر المرفقات بيفتح ورقة المرفقات (شيت زي واتساب)',
      (tester) async {
    await openChat(tester);
    expect(find.text('الصور ومقاطع الفيديو'), findsNothing);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('الصور ومقاطع الفيديو'), findsOneWidget);
    expect(find.text('مستند'), findsOneWidget);
    expect(find.text('الكاميرا'), findsOneWidget);
    expect(find.text('مقطع صوتي'), findsOneWidget);
  });

  testWidgets('اختيار بند بيقفل الورقة', (tester) async {
    await openChat(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('مستند'), findsOneWidget);
    await tester.tap(find.text('مستند'));
    await tester.pumpAndSettle();
    expect(find.text('مستند'), findsNothing,
        reason: 'الورقة فضلت مفتوحة بعد ما البند اتنفّذ');
  });

  testWidgets('الدوسة على «الصور ومقاطع الفيديو» بتشتغل والتلميح ظاهر',
      (tester) async {
    await openChat(tester, dismissHint: false);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الصور ومقاطع الفيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('الصور ومقاطع الفيديو'), findsNothing,
        reason: 'البند زينة — الدوسة ماعملتش حاجة');
  });

  testWidgets('التلميح فوق مربع الكتابة من غير تراكب', (tester) async {
    await openChat(tester, dismissHint: false);
    final Finder hintText = find.text('اضغط مطوّلًا على المايك عشان تسجل');
    expect(hintText, findsOneWidget);
    final Rect banner = tester.getRect(hintText);
    final Rect field = tester.getRect(find.byType(TextField).first);
    expect(banner.bottom <= field.top, isTrue,
        reason: 'التلميح فوق مربع الكتابة: ${banner.bottom} > ${field.top}');
  });

  testWidgets('الكتابة بترجّع التلميح يختفي', (tester) async {
    await openChat(tester, dismissHint: false);
    expect(find.text('اضغط مطوّلًا على المايك عشان تسجل'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'أ');
    await tester.pumpAndSettle();
    expect(find.text('اضغط مطوّلًا على المايك عشان تسجل'), findsNothing,
        reason: 'أول حرف = تفاعل، والتلميح بيمشي');
  });

}
