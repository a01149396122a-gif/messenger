// test-quality: ويدجت تست بيعيد إنتاج عيب التمرير بالظبط (آخر رسالة تحت الشاشة) — بيقيس موضع الصف في الـviewport، مش لقطة.
//
// العيب من الفحص على الباندل المنشور: الشات بيفتح وبيقف على الرسالة اللي
// **قبل** الأخيرة بالظبط، وكل رسالة جديدة توصل والشات مفتوح بتقع تحت
// الشاشة. المستخدم يحسب إن الرسالة ما وصلتش أو إن التطبيق بيهنج.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

ChatMessage _msg(int seq) => message(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      content: 'msg $seq',
      createdAt: DateTime(2026, 12, 20, 10).add(Duration(minutes: seq)),
    );

List<ChatMessage> _history(int count) =>
    <ChatMessage>[for (var i = 1; i <= count; i++) _msg(i)];

/// الـviewport بتاع القايمة (مش الشاشة كلها: فيه هيدر وكومبوزر).
Rect _listViewport(WidgetTester tester) =>
    tester.getRect(find.byType(ListView));

/// الصف ظاهر بالكامل جوه القايمة؟ (صف مبني بره الشاشة بيرجع false)
bool _fullyVisible(WidgetTester tester, String text) {
  final Finder finder = find.text(text);
  if (finder.evaluate().isEmpty) return false;
  final Rect row = tester.getRect(finder.last);
  final Rect viewport = _listViewport(tester);
  return row.top >= viewport.top - 0.5 && row.bottom <= viewport.bottom + 0.5;
}

ScrollPosition _position(WidgetTester tester) =>
    tester.widget<ListView>(find.byType(ListView)).controller!.position;

Future<FakeRepository> _open(
  WidgetTester tester,
  List<ChatMessage> messages, {
  StreamController<List<ChatMessage>>? live,
  int ceiling = 60,
}) async {
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[directChat(seq: ceiling)],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );
  repo.watchController = live;
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(ChatScreen(repository: repo, me: repo.me, chat: directChat(seq: ceiling))),
  );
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('أول فتح: آخر رسالة ظاهرة من غير أي scroll', (WidgetTester tester) async {
    await _open(tester, _history(20));
    expect(
      _fullyVisible(tester, 'msg 20'),
      isTrue,
      reason: 'آخر رسالة (msg 20) لازم تكون جوه الشاشة أول ما الشات يفتح',
    );
  });

  testWidgets('خمس رسايل ورا بعض: كل واحدة تفضل ظاهرة', (WidgetTester tester) async {
    final StreamController<List<ChatMessage>> live =
        StreamController<List<ChatMessage>>.broadcast();
    addTearDown(live.close);
    await _open(tester, _history(20), live: live);

    for (var seq = 21; seq <= 25; seq++) {
      live.add(<ChatMessage>[_msg(seq)]);
      await _settle(tester);
      expect(
        _fullyVisible(tester, 'msg $seq'),
        isTrue,
        reason: 'رسالة $seq وصلت والقايمة وقفت قبلها',
      );
    }
  });

  testWidgets('راجع لفوق يقرأ: الرسالة الجديدة مايتزحلقش لها',
      (WidgetTester tester) async {
    final StreamController<List<ChatMessage>> live =
        StreamController<List<ChatMessage>>.broadcast();
    addTearDown(live.close);
    await _open(tester, _history(30), live: live);

    // القايمة معكوسة، فالسحب مش مضمون في تست: بنحرّك الموضع مباشرة
    // (نفس اللي بيحصل لما المستخدم يعمل scroll ويسيب).
    _position(tester).jumpTo(300);
    await _settle(tester);
    final double before = _position(tester).pixels;
    expect(before, greaterThan(0), reason: 'لازم يكون بعد عن آخر الشات');

    live.add(<ChatMessage>[_msg(31)]);
    await _settle(tester);

    expect(_position(tester).pixels, before,
        reason: 'المستخدم بيقرأ فوق: ممنوع القايمة تتزحلق');
    expect(_fullyVisible(tester, 'msg 31'), isFalse);
  });
}
