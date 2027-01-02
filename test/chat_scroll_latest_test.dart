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

/// محادثة بحدّ قراءة معيّن: `readUpTo` = آخر رسالة مقروءة عندي.
ChatSummary _chat({int readUpTo = 0, int seq = 60}) => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: seq,
      myLastReadSeq: readUpTo,
      unreadCount: readUpTo == 0 ? 0 : seq - readUpTo,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله'),
        ChatMemberInfo(userId: 'friend', role: ChatRole.member, username: 'sara', displayName: 'سارة'),
      ],
      lastMessageText: 'msg $seq',
      lastMessageAt: DateTime(2026, 12, 20, 10),
    );

Future<FakeRepository> _open(
  WidgetTester tester,
  List<ChatMessage> messages, {
  StreamController<List<ChatMessage>>? live,
  int ceiling = 60,
  ChatSummary? chat,
  String? initialMessageId,
}) async {
  final ChatSummary summary = chat ?? _chat(seq: ceiling);
  final FakeRepository repo = FakeRepository(
    chats: <ChatSummary>[summary],
    messages: <String, List<ChatMessage>>{'chat-1': messages},
  );
  repo.watchController = live;
  // البث الحقيقي بيبعت أول صفحة على نفس الستريم، فالتست بيعمل زيه.

  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    _app(ChatScreen(
      repository: repo,
      me: repo.me,
      chat: summary,
      initialMessageId: initialMessageId,
    )),
  );
  if (live != null) {
    live.add(messages);
  }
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

  testWidgets('الأحدث بتوصل بعد أول تعبئة: بتنزل تحت الشاشة لوحدها',
      (WidgetTester tester) async {
    // إعادة إنتاج عيب الفحص: شات بارد، أول تعبئة ناقصة (١٩ من ٢٠)،
    // والأحدث بتوصل على البث بعدها بـ~٢ ثانية.
    final StreamController<List<ChatMessage>> live =
        StreamController<List<ChatMessage>>.broadcast();
    addTearDown(live.close);
    await _open(tester, _history(19), live: live, ceiling: 20);
    expect(_fullyVisible(tester, 'msg 19'), isTrue,
        reason: 'أول تعبئة المفروض تقف على آخر رسالة موجودة');
    live.add(_history(20));
    await _settle(tester);
    expect(
      _fullyVisible(tester, 'msg 20'),
      isTrue,
      reason: 'الرسالة الجديدة لازم تبان تحت من غير تمرير من المستخدم',
    );
  });

  testWidgets('نسخة أقدم من نفس الرسالة ما بتكتبش فوق الأحدث',
      (WidgetTester tester) async {
    // الشبكة بترجع قبل الكاش/البث المتأخر: صف أحدث بـrevision أعلى لازم
    // يفضل، وأي نسخة أقدم توصل بعده بتتجاهل.
    final StreamController<List<ChatMessage>> live =
        StreamController<List<ChatMessage>>.broadcast();
    addTearDown(live.close);
    await _open(tester, _history(20), live: live, ceiling: 20);
    final List<ChatMessage> base = _history(19);
    ChatMessage at(int revision, String content) => ChatMessage(
          id: 'm20',
          chatId: 'chat-1',
          seq: 20,
          senderId: 'friend',
          content: content,
          revision: revision,
          createdAt: DateTime(2026, 12, 20, 10, 20),
        );
    live.add(<ChatMessage>[...base, at(9, 'جديد')]);
    await _settle(tester);
    expect(find.text('جديد'), findsOneWidget);
    // نسخة أقدم بترجع متأخرة (كاش/إيكو): ممنوع تمسح الأحدث.
    live.add(<ChatMessage>[...base, at(2, 'قديم')]);
    await _settle(tester);
    expect(find.text('قديم'), findsNothing,
        reason: 'نسخة أقدم ما بتمسحش نسخة أحدث');
    expect(find.text('جديد'), findsOneWidget);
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

  testWidgets('رسالة واحدة غير مقروءة: الفاصل والرسالة الجديدة ظاهرين',
      (WidgetTester tester) async {
    // واتساب بتحط فاصل «رسايل جديدة» فوق أول رسالة غير مقروءة. لما اللي
    // تحت الفاصل كله بيدخل الشاشة، المستخدم لازم يشوفه — مش يقف على
    // الفاصل والرسالة الجديدة تحت الشاشة.
    await _open(tester, _history(20), chat: _chat(readUpTo: 19));
    expect(_fullyVisible(tester, 'msg 20'), isTrue,
        reason: 'رسالة واحدة غير مقروءة لازم تبان من غير scroll');
  });

  testWidgets('٢٠ غير مقروء: الأحدث ظاهر، والفاصل فوق بالتمرير',
      (WidgetTester tester) async {
    // السلوك المعتمد دلوقتي: الشات بيفتح على الأحدث (شكوى عبدالله كانت
    // «بفتح الشات ومش شايف الجديدة»)، والفاصل فوق لما يعمل scroll.
    // الفاصل عند أعلى الشاشة من أول مرة = دفعة جاية (محتاج قياس أدق).
    await _open(tester, _history(40), chat: _chat(readUpTo: 20));
    expect(_fullyVisible(tester, 'msg 40'), isTrue,
        reason: 'الأحدث لازم يبان أول ما الشات يفتح');
    expect(find.text('رسايل جديدة'), findsNothing,
        reason: 'الفاصل فوق، مش في الشاشة الأولى');
    // التمرير لفوق بيوصّل للفاصل.
    _position(tester).jumpTo(600);
    await _settle(tester);
    expect(find.text('رسايل جديدة'), findsOneWidget,
        reason: 'الفاصل لازم يبقى موجود في القايمة لما نوصل له');
  });

  testWidgets('فتح من البحث على رسالة معيّنة: الموضع مالوش علاقة بالآخر',
      (WidgetTester tester) async {
    await _open(
      tester,
      _history(40),
      chat: _chat(readUpTo: 20),
      initialMessageId: 'm25',
    );
    expect(_fullyVisible(tester, 'msg 25'), isTrue,
        reason: 'الرسالة المطلوبة لازم تبان');
    expect(_fullyVisible(tester, 'msg 40'), isFalse,
        reason: 'ماينزلش للآخر لما الشات مفتوح على رسالة معيّنة');
  });

  testWidgets('منطقة الرسايل بتضيق (بانر/كيبورد): آخر رسالة تفضل ظاهرة',
      (WidgetTester tester) async {
    await _open(tester, _history(20));
    expect(_fullyVisible(tester, 'msg 20'), isTrue);
    // بانر بياخد ٧٨px من فوق = القايمة بقت أقصر بنفس المقدار.
    tester.view.physicalSize = const Size(412, 837);
    await _settle(tester);
    expect(_fullyVisible(tester, 'msg 20'), isTrue,
        reason: 'القايمة ضاقت وآخر رسالة لازم تفضل فوق شريط الكتابة');
  });
}
