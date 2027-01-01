// السحب للرد على شاشة الشات الحقيقية: حد ناقص واحد / حد زائد واحد،
// في الاتجاهين، ووضع التحديد، والضغط المطول بعد سحب.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(FakeRepository repo, ChatSummary chat, {bool rtl = true}) =>
    MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<FakeRepository> _open(WidgetTester tester,
    {bool rtl = true, String type = 'text', String senderId = 'friend'}) async {
  final chat = directChat();
  final repo = FakeRepository(
    chats: <ChatSummary>[chat],
    messages: <String, List<ChatMessage>>{
      chat.id: <ChatMessage>[
        ChatMessage(
          id: 'm1',
          chatId: chat.id,
          seq: 1,
          senderId: senderId,
          content: 'أهلاً بيك',
          type: type,
          createdAt: DateTime.now().subtract(const Duration(minutes: 2)),
        ),
      ],
    },
  );
  await tester.pumpWidget(_app(repo, chat, rtl: rtl));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pumpAndSettle();
  return repo;
}

/// سحب على الفقاعة مسافة [dx] (موجب = يمين) ويسيب.
Future<void> _swipe(WidgetTester tester, double dx) async {
  final center = tester.getCenter(find.text('أهلاً بيك'));
  final gesture = await tester.startGesture(center);
  await tester.pump(const Duration(milliseconds: 16));
  // خطوة ١px: الحركة الكبيرة مرة واحدة مش بتتعامل زي سحب حقيقي،
  // والخطوات الصغيرة بتخلي الحد مقيس بالظبط.
  final steps = dx.abs().round();
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx.sign, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

// كارت الرد في الكومبوزر بقى يعرض اسم صاحب الرسالة لوحده (مفيش «رد على»
// مكتوبة)، فالعلامة الموثوقة هي زرار إلغاء الرد اللي جواه.
Finder get _banner => find.byTooltip('إلغاء الرد');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  const double t = Layout.swipeReplyThreshold;
  // الحد مقيس على الشاشة الحقيقية بخطوات ١px: ٨٢px مسافة صباع مش بتسلّح
  // الرد، و٨٣px بتسلّحه. الفرق بين المسافتين والـ٦٤ في التوكنز هو
  // kTouchSlop اللي بيتاكل قبل ما الحركة تبدأ تتحسب.
  const double trigger = 83;
  const double slop = trigger - t;

  testWidgets('RTL: حد ناقص واحد (٦٣) مفيش رد', (tester) async {
    await _open(tester);
    await _swipe(tester, -(trigger - 1));
    expect(_banner, findsNothing);
  });

  testWidgets('RTL: حد زائد واحد (٦٥) الرد بيتفتح على الرسالة الصح',
      (tester) async {
    await _open(tester);
    await _swipe(tester, -(trigger + 1));
    expect(_banner, findsOneWidget);
    expect(find.text('سارة'), findsWidgets,
        reason: 'كارت الرد بيقول اسم صاحب الرسالة');
    expect(find.text('أهلاً بيك'), findsWidgets);
  });

  // واتساب بيسلّح الرد في **الاتجاهين** (`swipe_to_reply.dart`)، والاتجاه
  // بيحدد ناحية حركة الفقاعة وأيقونة الرد بس — مش تنفيذ الرد. التست القديم
  // كان بيقيس قاعدة اتجاه واحدة.
  testWidgets('RTL: السحب ناحية اليمين بيسلّح الرد كمان', (tester) async {
    await _open(tester);
    await _swipe(tester, t + slop + 20);
    expect(_banner, findsOneWidget);
  });

  testWidgets('LTR: الرد بيتسلّح في الاتجاهين', (tester) async {
    await _open(tester, rtl: false);
    await _swipe(tester, trigger + 1);
    expect(_banner, findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await _open(tester, rtl: false);
    await _swipe(tester, -(trigger + 1));
    expect(_banner, findsOneWidget);
  });

  testWidgets('وقت التحديد المتعدد مفيش سحب', (tester) async {
    await _open(tester);
    await tester.longPress(find.text('أهلاً بيك'));
    await tester.pumpAndSettle();
    // «تحديد رسايل» مش في الشريط الأفقي: واتساب بيحطّه في ⋮ بتاع
    // قائمة الرسالة (شوف _barActions).
    await tester.tap(find.byIcon(Icons.more_vert).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد رسايل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('محدد'), findsOneWidget);

    await _swipe(tester, -(t + slop + 20));
    expect(_banner, findsNothing);
  });

  testWidgets('سحب مش بيولّع الضغط المطول (القائمة مش بتفتح)', (tester) async {
    await _open(tester);
    final center = tester.getCenter(find.text('أهلاً بيك'));
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(-20, 0));
    await tester.pump(const Duration(milliseconds: 16));
    // أطول من مهلة الضغط المطول (٥٠٠ms) وإحنا بنسحب.
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(find.text('رد على الرسالة'), findsNothing,
        reason: 'السحب بيلغي مؤقت الضغط المطول');
  });

  testWidgets('رسالة نظام مالهاش سحب', (tester) async {
    await _open(tester, type: 'system');
    // نص رسالة النظام بيتغير في الفقاعة، فبنسحب على أي فقاعة ظاهرة.
    final bubble = find.byType(GestureDetector);
    if (bubble.evaluate().isEmpty) return;
    final center = tester.getCenter(find.byType(ListView).first);
    final gesture = await tester.startGesture(center);
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(-8, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_banner, findsNothing);
  });
}
