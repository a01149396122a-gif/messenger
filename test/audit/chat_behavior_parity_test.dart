// تدقيق سلوك: شاشة الشات والرسايل — كل سلوك بيتشغّل من الواجهة الحقيقية،
// والنتيجة بتتقاس على النداء اللي راح للريبو أو على اللي المستخدم شايفه.
//
// القاعدة: تست بيقيس حاجة مش موجودة = فشل، مش سطر في اللوج.
//
// بيتشغل بـ: flutter test test/audit/chat_behavior_parity_test.dart
//
// ═══ فخاخ في الهارنس بتخلي التست يعدّي وهو مش بيقيس حاجة ═══
// ١) صفوف نتايج البحث بتترسم بـHighlightedText (RichText) مش Text،
//    فـ`find.text` مش بيلاقيها. تست كان «بينجح» لأنه بيلاقي نص الفقاعة في
//    الشات ورا الشيت. الصح: ListTile جوه SearchMessagesSheet.
// ٢) من غير mock لـ`SystemChannels.platform`، نداء `Clipboard.setData`
//    مابيرجعش خالص في التست، فزرار «نسخ» بيبان ميّت وهو شغال.
// ٣) التوست بيعوم فوق آخر رسالة وبيمنع الضغط المطول عليها (استنى ٥ ثواني)،
//    وقائمة الرسالة ليها قفل ٥٠٠ms بالساعة الحقيقية بين فتحين (runAsync،
//    مش pump).
// ═══════════════════════════════════════════════════════════
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/chat_search_bar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';
import '../message_menu_test_utils.dart';

/// آخر نص اتكتب في الحافظة (من الـmock).
String? _clipboard;

/// بيسجّل حافظة وهمية: من غيرها نداء Clipboard.setData مابيرجعش في التست.
void _mockClipboard(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        _clipboard = (call.arguments as Map<dynamic, dynamic>)['text'] as String?;
      }
      return null;
    },
  );
  addTearDown(() => tester.binding.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));
}

Widget _app(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(milliseconds: 400));
}

ChatMessage _m({
  String id = 'm1',
  int seq = 1,
  String senderId = 'friend',
  String content = 'أهلاً بيك',
  DateTime? createdAt,
}) =>
    ChatMessage(
      id: id,
      chatId: 'chat-1',
      seq: seq,
      senderId: senderId,
      content: content,
      type: 'text',
      createdAt: createdAt ?? DateTime.now().subtract(const Duration(minutes: 3)),
    );

Future<FakeRepository> _open(
  WidgetTester tester, {
  List<ChatMessage>? messages,
  List<ChatSummary>? chats,
  Map<String, List<ChatMessage>>? extraMessages,
}) async {
  final ChatSummary chat = directChat();
  final Map<String, List<ChatMessage>> byChat =
      <String, List<ChatMessage>>{
    chat.id: messages ?? <ChatMessage>[_m()],
  };
  if (extraMessages != null) byChat.addAll(extraMessages);
  final FakeRepository repo = FakeRepository(
    chats: chats ?? <ChatSummary>[chat],
    messages: byChat,
  );
  await tester.pumpWidget(_app(repo, chat));
  await _settle(tester);
  await tester.pumpAndSettle();
  return repo;
}

/// الضغط المطول على رسالة عشان تفتح قائمتها.
///
/// بنضغط على أول نص الرسالة مش على مركزه: في الرسالة الصادرة القصيرة
/// كبسولة الوقت والتكات بتقعد فوق نص الفقاعة، والمركز بيقع عليها.
Future<void> _menu(WidgetTester tester, String text) async {
  final Finder target = find.text(text).first;
  final Rect r = tester.getRect(target);
  await tester.longPressAt(Offset(r.left + 6, r.top + 4));
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// بينتظر الوقت الحقيقي شوية.
///
/// الشات بيمنع فتح قائمتين ورا بعض في أقل من ٥٠٠ms (قفل ضد التكرار)، والقفل
/// بالساعة الحقيقية مش بساعة التست — فبنستنى زي المستخدم بدل ما نحاول نفتح
/// القايمة فورًا ونسجّل فشل مش بتاع التطبيق.
Future<void> _coolDown(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 600)),
  );
  await tester.pumpAndSettle();
}

/// بيدوس بند في قائمة الرسالة (شريط أو «⋮»).
Future<void> _menuItem(WidgetTester tester, String label) async {
  await tapMessageMenuLabel(tester, label);
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// سحب أفقي على الفقاعة (موجب = يمين) ويسيب.
Future<void> _swipe(WidgetTester tester, String text, double dx) async {
  final Offset center = tester.getCenter(find.text(text).first);
  final TestGesture gesture = await tester.startGesture(center);
  await tester.pump(const Duration(milliseconds: 16));
  final int steps = dx.abs().round();
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx.sign, 0));
    await tester.pump(const Duration(milliseconds: 4));
  }
  await gesture.up();
  await _settle(tester);
  await tester.pumpAndSettle();
}

/// بيفتح شيت البحث ويكتب الاستعلام، ويرجّع finder للشيت.
///
/// صفوف النتايج بتترسم بـHighlightedText (RichText) مش Text، فمابنفعش
/// ندوّر على النص بـfind.text — بندوّر على صف ListTile جوه الشيت.
/// البحث بقى **شريط في الهيدر** (`ChatSearchBar`) مش شيت: نفس بند القائمة
/// «بحث في المحادثة» بيفتح الشريط، والنتايج بتتعرض بالعدّاد والأسهم وبالنط
/// للسطر في المحادثة نفسها. الشيت فضل بس لزرار «كل النتايج».
Future<Finder> _search(WidgetTester tester, String query) async {
  await _chatMenu(tester);
  // بند القايمة اسمه «بحث» (كان «بحث في المحادثة»).
  await tester.tap(find.text('بحث'));
  await _settle(tester);
  await tester.pumpAndSettle();
  final Finder bar = find.byType(ChatSearchBar);
  expect(bar, findsOneWidget, reason: 'شريط البحث مافتحش');
  final Finder field =
      find.descendant(of: bar, matching: find.byType(TextField));
  await tester.enterText(field.first, query);
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pumpAndSettle();
  return bar;
}

/// الرسالة على الشاشة فعلًا (جوه حدود العرض)؟
///
/// مابنستخدمش hitTestable هنا: بعد ما شيت البحث يقفل بيفضل الـModalBarrier
/// بتاعه في الشجرة لفريم، فكل حاجة تحته بتطلع «مش قابلة للمس» وهي ظاهرة.
bool _onScreen(WidgetTester tester, String text) {
  final Finder f = find.text(text);
  if (f.evaluate().isEmpty) return false;
  final Size screen = tester.view.physicalSize / tester.view.devicePixelRatio;
  final Rect r = tester.getRect(f.first);
  return r.top >= 0 && r.bottom <= screen.height && r.height > 0;
}

/// نص صف النتيجة زي ما المستخدم شايفه.
String _rowText(WidgetTester tester, Finder row) {
  final Finder rich =
      find.descendant(of: row, matching: find.byType(RichText));
  final RichText widget = tester.widget<RichText>(rich.first);
  return widget.text.toPlainText();
}

/// قايمة «⋮» بتاعة هيدر المحادثة.
Future<void> _chatMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await _settle(tester);
  await tester.pumpAndSettle();
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3P|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    _clipboard = null;
  });

  testWidgets('إرسال نص: الرسالة تروح للسيرفر وتظهر في الشات', (tester) async {
    final repo = await _open(tester);
    await tester.enterText(find.byType(TextField).first, 'تجربة إرسال');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).first);
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c == 'sendMessage:تجربة إرسال'), isNotEmpty,
        reason: 'الإرسال ماوصلش للسيرفر');
    expect(find.text('تجربة إرسال'), findsOneWidget,
        reason: 'الرسالة مابانتش في الشات بعد الإرسال');
    _verdict('إرسال نص', 'شغال', 'sendMessage + الفقاعة ظهرت');
  });

  testWidgets('رد على رسالة: البانر يظهر والرد يتمربط بالأصل', (tester) async {
    final repo = await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'رد على الرسالة');

    // بانر الرد بيعرض **اسم صاحب الرسالة ونصها** (زي واتساب)، مش سطر
    // «رد على سارة». العلامة اللي بتأكد ظهوره هي زرار «إلغاء الرد».
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget,
        reason: 'بانر الرد ماظهرش بعد «رد على الرسالة»');
    expect(find.text('سارة'), findsNWidgets(2),
        reason: 'اسم صاحب الرسالة مابانش في بانر الرد');
    await tester.enterText(find.byType(TextField).first, 'ردي');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).first);
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(repo.sent, hasLength(1), reason: 'الرد مابعتش');
    expect(repo.sent.single.replyTo, 'm1',
        reason: 'الرد مش مربوط بالرسالة الأصلية');
    _verdict('رد على رسالة', 'شغال', 'replyTo=m1');
  });

  testWidgets('تحويل رسالة: قائمة المحادثات وتتبعت للاختيار', (tester) async {
    final repo = await _open(
      tester,
      chats: <ChatSummary>[directChat(), directChat(id: 'chat-2')],
    );
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'تحويل');

    expect(find.text('تحويل لـ'), findsOneWidget,
        reason: 'قايمة التحويل مافتحتش');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'سارة'));
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حوّل (١)'));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(repo.sent, hasLength(1), reason: 'التحويل مابعتش');
    expect(repo.sent.single.chatId, 'chat-2', reason: 'التحويل راح لغلط');
    expect(repo.sent.single.isForwarded, isTrue,
        reason: 'الرسالة المحوّلة مش متعلّمة كتحويل');
    _verdict('تحويل', 'شغال', 'sendMessage لـchat-2 + isForwarded');
  });

  testWidgets('حذف عندي: النداء يروح deleteMyMessages بعد مهلة التراجع',
      (tester) async {
    final repo = await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'حذف عندي');
    // بنود الحذف كلها بقت بتمر بدايلوج واحد («حذف عندي» / «حذف للجميع»).
    await confirmDeleteDialog(tester);

    // وقت التراجع: «بيتشال…» مش «اتشالت» — النجاح بيتقال بعد رد السيرفر.
    expect(find.text('بيتشال من عندك…'), findsOneWidget,
        reason: 'مفيش حالة انتظار ولا زرار تراجع بعد «حذف عندي»');
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')), isEmpty,
        reason: 'الحذف اتنفّذ قبل مهلة التراجع');
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1,
        reason: 'deleteMyMessages ماتناداش بعد المهلة');
    expect(repo.calls.where((c) => c == 'deleteMessage:m1'), isEmpty,
        reason: '«حذف عندي» نادى الحذف للجميع');
    expect(find.text('اتشالت من عندك'), findsOneWidget,
        reason: 'النجاح ما اتقالش بعد ما السيرفر أكّد');
    _verdict('حذف عندي', 'شغال', 'deleteMyMessages:1 بعد ٦ ثواني');
  });

  testWidgets('حذف للجميع: بيسأل الأول وبعدها deleteMessage', (tester) async {
    final repo = await _open(
      tester,
      messages: <ChatMessage>[_m(senderId: 'me', content: 'رسالتي')],
    );
    await _menu(tester, 'رسالتي');
    await _menuItem(tester, 'حذف للجميع');

    expect(find.text('حذف الرسالة'), findsOneWidget,
        reason: 'الحذف للجميع اتنفّذ من غير تأكيد');
    await confirmDeleteDialog(tester, choose: 'حذف للجميع');
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c == 'deleteMessage:m1').length, 1,
        reason: 'deleteMessage ماتناداش بعد التأكيد');
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')), isEmpty,
        reason: '«حذف للجميع» نادى الحذف عندي');
    _verdict('حذف للجميع', 'شغال', 'تأكيد + deleteMessage:m1');
  });

  testWidgets('تعديل رسالة: النص يتغير عند السيرفر وفي الفقاعة',
      (tester) async {
    final repo = await _open(
      tester,
      messages: <ChatMessage>[
        _m(senderId: 'me', content: 'نص قديم'),
      ],
    );
    await _menu(tester, 'نص قديم');
    await _menuItem(tester, 'تعديل');

    expect(find.text('تعديل الرسالة'), findsOneWidget,
        reason: 'حوار التعديل مافتحش');
    await tester.enterText(find.byType(TextField).last, 'نص جديد');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c == 'editMessage:m1:نص جديد'), isNotEmpty,
        reason: 'التعديل ماوصلش للسيرفر');
    expect(find.text('نص جديد'), findsOneWidget,
        reason: 'الفقاعة لسه بتقول النص القديم');
    _verdict('تعديل', 'شغال', 'editMessage + الفقاعة اتحدثت');
  });

  testWidgets('حفظ الرسالة: نجمة على الرسالة', (tester) async {
    final repo = await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'احفظ الرسالة');

    expect(repo.calls.where((c) => c == 'starMessage:m1'), isNotEmpty,
        reason: '«احفظ الرسالة» ماناداش starMessage');
    expect(repo.starred, contains('m1'));

    // بعد الحفظ البند بيقلب: «شيلها من المحفوظات» وبيعمل unstar.
    // توست «اتحفظت» بيعوم فوق الرسالة الوحيدة (هي في آخر الشات) وبيمنع
    // الضغط المطول — بنستناه يمشي، وبنستنى كمان القفل الزمني بين قائمتين.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await _coolDown(tester);
    await _menu(tester, 'أهلاً بيك');
    expect(messageMenuLabel('شيلها من المحفوظات'), findsWidgets,
        reason: 'البند ماقلش لـ«شيلها من المحفوظات» بعد الحفظ');
    await _menuItem(tester, 'شيلها من المحفوظات');
    expect(repo.calls.where((c) => c == 'unstarMessage:m1'), isNotEmpty,
        reason: '«شيلها من المحفوظات» ماناداش unstarMessage');
    expect(repo.starred, isNot(contains('m1')));
    _verdict('حفظ الرسالة', 'شغال', 'starMessage ثم unstarMessage');
  });

  testWidgets('تحديد رسايل متعددة: العنوان يعدّ والفعل يتنفّذ على الكل',
      (tester) async {
    final repo = await _open(
      tester,
      messages: <ChatMessage>[
        _m(id: 'm1', seq: 1, content: 'الأولى'),
        _m(id: 'm2', seq: 2, content: 'التانية'),
      ],
    );
    await _menu(tester, 'الأولى');
    await _menuItem(tester, 'تحديد رسايل');
    expect(find.textContaining('محدد'), findsOneWidget,
        reason: 'وضع التحديد مافتحش');

    // دوسة تانية بتضيف رسالة تانية للتحديد.
    await tester.tap(find.text('التانية'));
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('٢ محدد'), findsOneWidget,
        reason: 'التحديد مازادش للتانية');

    await tester.tap(find.byTooltip('حفظ').first);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c == 'starMessage:m1'), isNotEmpty,
        reason: 'الأولى ماتحفظتش');
    expect(repo.calls.where((c) => c == 'starMessage:m2'), isNotEmpty,
        reason: 'التانية ماتحفظتش — الفعل مش على كل المحدد');
    _verdict('تحديد متعدد', 'شغال', '٢ محدد + starMessage للاتنين');
  });

  testWidgets('بحث في المحادثة: النتيجة بتوصل وتنط للسطر', (tester) async {
    final repo = await _open(
      tester,
      messages: <ChatMessage>[
        _m(id: 'm1', seq: 1, content: 'كلام عادي'),
        _m(id: 'm2', seq: 2, content: 'فيه كلمة تفاح'),
      ],
    );
    await _search(tester, 'تفاح');
    expect(repo.calls.where((c) => c == 'searchMessages:تفاح'), isNotEmpty,
        reason: 'البحث ماناداش السيرفر');
    expect(find.text('١ من ١'), findsOneWidget,
        reason: 'العدّاد مش «١ من ١» — نتيجة واحدة بس فيها «تفاح»');
    expect(_onScreen(tester, 'فيه كلمة تفاح'), isTrue,
        reason: 'الرسالة اللي فيها النتيجة مش ظاهرة في الشات');
    _verdict('بحث في المحادثة', 'شغال', 'searchMessages + العدّاد + الرسالة ظاهرة');
    // النط للسطر بيسيب مؤقت ٦٠٠ms (تمرير ناعم). من غير ما نستناه التست
    // بيسقط بـ«Pending timers» وهو ناجح.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
  });

  testWidgets('بحث في المحادثة: النتيجة القديمة تنط لها الشاشة',
      (tester) async {
    // ٣٠ رسالة: النتيجة في أول المحادثة والشاشة واقفة على الآخر.
    final List<ChatMessage> many = <ChatMessage>[
      for (var i = 1; i <= 30; i++)
        _m(
          id: 'm$i',
          seq: i,
          content: i == 1 ? 'رسالة رقم واحد قديمة' : 'رسالة رقم $i',
          createdAt: DateTime.now().subtract(Duration(minutes: 40 - i)),
        ),
    ];
    final repo = await _open(tester, messages: many);
    await _search(tester, 'قديمة');
    expect(repo.calls.where((c) => c == 'searchMessages:قديمة'), isNotEmpty);
    expect(find.text('١ من ١'), findsOneWidget,
        reason: 'العدّاد مش «١ من ١»');
    await _settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(_onScreen(tester, 'رسالة رقم واحد قديمة'), isTrue,
        reason: 'الشات مانطش للنتيجة القديمة — الرسالة مش على الشاشة');
    _verdict('الانتقال لنتيجة البحث', 'شغال', 'الرسالة القديمة بقت على الشاشة');
  });

  testWidgets('فواصل الأيام: اليوم وأمس بيظهروا مرة واحدة', (tester) async {
    final now = DateTime.now();
    await _open(
      tester,
      messages: <ChatMessage>[
        _m(id: 'm1', seq: 1, content: 'من امبارح',
            createdAt: now.subtract(const Duration(days: 1))),
        _m(id: 'm2', seq: 2, content: 'من النهارده', createdAt: now),
      ],
    );
    expect(find.text('اليوم'), findsOneWidget,
        reason: 'فاصل «اليوم» مش موجود');
    expect(find.text('أمس'), findsOneWidget,
        reason: 'فاصل «أمس» مش موجود');
    _verdict('فواصل الأيام', 'شغال', 'اليوم + أمس');
  });

  testWidgets('بند «انسخ النص» بيحط نص الرسالة في الحافظة', (tester) async {
    _mockClipboard(tester);
    await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'انسخ النص');

    expect(_clipboard, 'أهلاً بيك',
        reason: '«انسخ النص» ماحطش نص الرسالة في الحافظة');
    _verdict('بند انسخ النص', 'شغال', 'الحافظة = نص الرسالة');
  });

  testWidgets('رد بالسحب: السحب على الفقاعة بيفتح بانر الرد', (tester) async {
    final repo = await _open(tester);
    final double trigger = Layout.swipeReplyThreshold;
    await _swipe(tester, 'أهلاً بيك', -(trigger + 30));
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget,
        reason: 'السحب على الفقاعة مافتحش بانر الرد');

    await tester.enterText(find.byType(TextField).first, 'رد بالسحب');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).first);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(repo.sent.single.replyTo, 'm1',
        reason: 'الرد بالسحب مش مربوط بالرسالة');
    _verdict('رد بالسحب', 'شغال', 'بانر + replyTo=m1');
  });

  testWidgets('حذف المحدد: بينادي deleteMyMessages بعدد المحدد',
      (tester) async {
    final repo = await _open(
      tester,
      messages: <ChatMessage>[
        _m(id: 'm1', seq: 1, content: 'الأولى'),
        _m(id: 'm2', seq: 2, content: 'التانية'),
      ],
    );
    await _menu(tester, 'الأولى');
    await _menuItem(tester, 'تحديد رسايل');
    await tester.tap(find.text('التانية'));
    await _settle(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('حذف').first);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('حذف ٢ رسالة'), findsOneWidget,
        reason: 'مفيش تأكيد حذف جماعي بالعدد');
    // زرار التأكيد في الحوار ده اسمه «احذف» (مش «حذف» زي حوار الرسالة الواحدة).
    await tester.tap(find.text('احذف'));
    await _settle(tester);
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();

    expect(repo.calls.where((c) => c == 'deleteMyMessages:2').length, 1,
        reason: 'الحذف الجماعي ماناداش deleteMyMessages بالعدد الصح');
    _verdict('حذف المحدد', 'شغال', 'deleteMyMessages:2');
  });

  testWidgets('الرسالة المعدّلة عليها علامة «معدّلة»', (tester) async {
    await _open(
      tester,
      messages: <ChatMessage>[
        _m(senderId: 'me', content: 'نص قديم'),
      ],
    );
    await _menu(tester, 'نص قديم');
    await _menuItem(tester, 'تعديل');
    await tester.enterText(find.byType(TextField).last, 'نص جديد');
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(find.text('تم تعديل'), findsOneWidget,
        reason: 'الرسالة اتعدلت من غير علامة «تم تعديل»');
    _verdict('علامة التعديل', 'شغال', '«تم تعديل» ظهرت');
  });

  testWidgets('تعديل بعد نافذة الـ١٥ دقيقة: البند مايتعرضش', (tester) async {
    await _open(
      tester,
      messages: <ChatMessage>[
        _m(
          senderId: 'me',
          content: 'رسالة قديمة',
          createdAt: DateTime.now().subtract(const Duration(minutes: 20)),
        ),
      ],
    );
    await _menu(tester, 'رسالة قديمة');
    expect(messageMenuLabel('تعديل'), findsNothing,
        reason: '«تعديل» بيتعرض بعد ما النافذة تقفل — وعد بالسيرفر بيرفضه');
    _verdict('نافذة التعديل', 'شغال', '«تعديل» مختفي بعد ٢٠ دقيقة');
  });

  testWidgets('بانر الرد بيوري نص الرسالة الأصلية', (tester) async {
    await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'رد على الرسالة');
    // البانر بيوري اسم صاحب الرسالة ونصها، مش اسم بس: النص بيبقى في
    // الفقاعة وفي البانر، يعني مرتين.
    expect(find.text('أهلاً بيك'), findsNWidgets(2),
        reason: 'بانر الرد مش بيوري نص الرسالة الأصلية');
    _verdict('بانر الرد', 'شغال', 'اسم + نص الرسالة الأصلية');
  });

  testWidgets('إلغاء الرد: البانر يمشي والرسالة تتبعت من غير ربط',
      (tester) async {
    final repo = await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'رد على الرسالة');
    expect(find.byTooltip('إلغاء الرد'), findsOneWidget);
    await tester.tap(find.byTooltip('إلغاء الرد'));
    await _settle(tester);
    await tester.pumpAndSettle();
    // البانر بيتطوي (CollapsibleBar) ويفضل محتواه في الشجرة بارتفاع صفر
    // وبـIgnorePointer — فالمقياس الصح إنه بقى مش قابل للمس، مش إن النص
    // اتشال من الشجرة.
    expect(find.byTooltip('إلغاء الرد').hitTestable(), findsNothing,
        reason: '«إلغاء الرد» ماقفلش البانر');

    await tester.enterText(find.byType(TextField).first, 'من غير رد');
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.send_rounded).first);
    await _settle(tester);
    await tester.pumpAndSettle();
    expect(repo.sent.single.replyTo, isNull,
        reason: 'الرسالة اتبعتت مربوطة بالرد بعد ما اتلغى');
    _verdict('إلغاء الرد', 'شغال', 'البانر اتقفل وreplyTo فاضي');
  });

  testWidgets('«حذف عندي» متاح على رسالة الطرف التاني', (tester) async {
    final repo = await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    expect(messageMenuLabel('حذف عندي'), findsWidgets,
        reason: '«حذف عندي» مش متاح على رسالة حد تاني');
    await _menuItem(tester, 'حذف عندي');
    // الحذف بقى بيسأل الأول (نفس ديالوج «حذف عندي»/«حذف للجميع» بتاع
    // واتساب) — من غير التأكيد مفيش أي نداء للسيرفر.
    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'ديالوج تأكيد الحذف مافتحش');
    await tester.tap(find.byKey(const Key('delete_for_me')));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 7));
    await tester.pumpAndSettle();
    expect(repo.calls.where((c) => c.startsWith('deleteMyMessages')).length, 1,
        reason: 'الحذف عندي على رسالة حد تاني ماناداش السيرفر');
    _verdict('حذف عندي على رسالة غيري', 'شغال', 'deleteMyMessages:1');
  });

  testWidgets('نسخ المحدد بيجمع الرسايل بسطر جديد', (tester) async {
    _mockClipboard(tester);
    await _open(
      tester,
      messages: <ChatMessage>[
        _m(id: 'm1', seq: 1, content: 'الأولى'),
        _m(id: 'm2', seq: 2, content: 'التانية'),
      ],
    );
    await _menu(tester, 'الأولى');
    await _menuItem(tester, 'تحديد رسايل');
    await tester.tap(find.text('التانية'));
    await _settle(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نسخ').first);
    await _settle(tester);
    await tester.pumpAndSettle();

    expect(_clipboard, 'الأولى\nالتانية',
        reason: 'نسخ المحدد مش جامع الرسالتين بسطر جديد');
    _verdict('نسخ المحدد', 'شغال', 'الاتنين في الحافظة');
  });

  testWidgets('بند «معلومات الرسالة» بيفتح شيت التفاصيل', (tester) async {
    await _open(tester);
    await _menu(tester, 'أهلاً بيك');
    await _menuItem(tester, 'معلومات الرسالة');

    expect(find.text('احتفظ بالرسالة'), findsOneWidget,
        reason: 'شيت معلومات الرسالة مافتحش');
    _verdict('بند معلومات الرسالة', 'شغال', 'شيت التفاصيل + زر الاحتفاظ');
  });
}
