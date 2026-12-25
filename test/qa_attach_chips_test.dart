import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// شرائح المرفقات (فريم ١٠٨): المعرض / ملفات وصوت / كاميرا فوق مربع الكتابة،
/// مش بوتوم شيت.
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

  testWidgets('زر المرفقات بيفتح شرائح، مش شيت', (tester) async {
    await openChat(tester);
    expect(find.text('المعرض'), findsNothing);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('المعرض'), findsOneWidget);
    expect(find.text('ملفات وصوت'), findsOneWidget);
    expect(find.text('كاميرا'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing,
        reason: 'المرفقات بقت شرائح مش بوتوم شيت');
  });

  testWidgets('الشرائح فوق مربع الكتابة (تحته في الشجرة يعني فوقه على الشاشة)',
      (tester) async {
    await openChat(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    final Rect chips = tester.getRect(find.text('المعرض'));
    final Rect field = tester.getRect(find.byType(TextField).first);
    expect(chips.bottom <= field.top, isTrue,
        reason: 'الشرائح مش فوق مربع الكتابة: ${chips.bottom} > ${field.top}');
  });

  testWidgets('الدوسة على «المعرض» بتشتغل حتى والتلميح ظاهر', (tester) async {
    await openChat(tester, dismissHint: false);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    final Rect chip = tester.getRect(
        find.ancestor(of: find.text('المعرض'), matching: find.byType(InkWell)).first);
    debugPrint('DIAG chipRect=$chip');
    await tester.tapAt(Offset(chip.left + 8, chip.center.dy));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    debugPrint('DIAG afterTap chips=${find.text('ملفات وصوت').evaluate().length}');
    expect(find.text('ملفات وصوت'), findsNothing,
        reason: 'onTap ماشتغلش — الشريحة زينة');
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

  testWidgets('التلميح بيرجع فوق الشرائح (نقرة سريعة على المايك) من غير تراكب',
      (tester) async {
    await openChat(tester, dismissHint: false);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('اضغط مطوّلًا على المايك عشان تسجل'), findsNothing,
        reason: 'التلميح لازم يختفي عند أول تفاعل');
    await tester.tap(find.byKey(const ValueKey<String>('mic')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final Finder hintText = find.text('اضغط مطوّلًا على المايك عشان تسجل');
    expect(hintText, findsOneWidget, reason: 'النقرة السريعة بترجّع التلميح');
    final Rect banner = tester.getRect(hintText);
    final Rect chips = tester.getRect(find.text('المعرض'));
    expect(banner.bottom <= chips.top, isTrue,
        reason: 'التلميح فوق الشرائح: ${banner.bottom} > ${chips.top}');
  });

  testWidgets('الكتابة بترجّع التلميح يختفي', (tester) async {
    await openChat(tester, dismissHint: false);
    expect(find.text('اضغط مطوّلًا على المايك عشان تسجل'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'أ');
    await tester.pumpAndSettle();
    expect(find.text('اضغط مطوّلًا على المايك عشان تسجل'), findsNothing,
        reason: 'أول حرف = تفاعل، والتلميح بيمشي');
  });

  testWidgets('SHOT شرائح المرفقات', (tester) async {
    await openChat(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/attach_chips.png'));
  });

  testWidgets('SHOT التلميح + الشرائح', (tester) async {
    await openChat(tester, dismissHint: false);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mic')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/attach_chips_hint.png'));
  });

  testWidgets('الزر بيفتح ويقفل الشرائح', (tester) async {
    await openChat(tester);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('ملفات وصوت'), findsOneWidget);
    await tester.tap(find.byTooltip('مرفقات').first);
    await tester.pumpAndSettle();
    expect(find.text('ملفات وصوت'), findsNothing);
  });
}
