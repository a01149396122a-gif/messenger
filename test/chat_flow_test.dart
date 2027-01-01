import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/widgets/message_actions_overlay.dart';

import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// بيبني شاشة الشات الحقيقية على ريبو في الذاكرة.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

/// بند في قائمة الرسالة.
///
/// القائمة بقت كارت بيتحرك مع نقطة الضغط (مش شيت من تحت)، وعلى شاشة
/// الاختبار القصيرة البنود اللي تحت بتتسحب جوه الكارت — فبنظبّط المكان
/// الأول زي ما المستخدم بيعمل.
Future<void> tapMessageMenuItem(WidgetTester tester, String label) async {
  // القايمة بقت كبسولة سريعة (أيقونات بتلميح = اسم البند) + زرار «⋮»
  // بيفتح باقي البنود بأسمائها (8534a28). فبندور بالاسم في التلميح الأول،
  // وبعدين في قايمة الزيادة.
  final Finder byTooltip = find.byTooltip(label);
  if (byTooltip.evaluate().isNotEmpty) {
    await tester.tap(byTooltip.first);
    await tester.pumpAndSettle();
    return;
  }
  // زرار «⋮» بتاع الكبسولة نفسه (فيه واحد تاني في هيدر الشات).
  final Finder more = find.descendant(
    of: find.byType(MessageActionsOverlay),
    matching: find.byIcon(Icons.more_vert),
  );
  if (more.evaluate().isNotEmpty) {
    await tester.tap(more.first);
    await tester.pumpAndSettle();
  }
  final Finder item = find.text(label);
  await tester.ensureVisible(item);
  await tester.pumpAndSettle();
  await tester.tap(item);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // الكاش المحلي بيستخدم SharedPreferences — في الاختبار بنحط قيم فاضية
    // بدل ما البلجن يقع.
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('كتابة رسالة وإرسالها تنادي الريبو وتظهر على الشاشة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'إزيك')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'رسالة جديدة');
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('sendMessage:رسالة جديدة')), isTrue);
    expect(find.textContaining('رسالة جديدة'), findsOneWidget);
  });

  testWidgets('الدوس المطول يفتح القائمة وفيها نسخ النص', (tester) async {
    // بنعترض قناة النظام ونسجّل اللي بيتحط في الكليبورد — أسرع وأثبت
    // من قراءة الكليبورد الحقيقي في بيئة الاختبار.
    final copied = <String>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments;
        if (args is Map && args['text'] is String) {
          copied.add(args['text'] as String);
        }
      }
      return null;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'انسخني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('انسخني'));
    await tester.pumpAndSettle();

    // البند بقى أيقونة بتلميح في الكبسولة.
    expect(find.byTooltip('انسخ النص'), findsOneWidget);
    await tapMessageMenuItem(tester, 'انسخ النص');

    expect(copied, contains('انسخني'));
  });

  testWidgets('حفظ رسالة من القائمة يظهر في المحفوظات', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'احفظني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('احفظني'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'احفظ الرسالة');

    expect(repo.starred.contains('m1'), isTrue);
  });

  testWidgets('البحث في الشات يرجّع النتيجة من الريبو', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'كلمة سر'),
          message(id: 'm2', chatId: 'chat-1', seq: 2, content: 'حاجة تانية'),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    // البحث بقى في قائمة ⋮ زي واتساب.
    await tester.tap(find.byTooltip('خيارات المحادثة'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'بحث'));
    await tester.pumpAndSettle();

    // شريط البحث بقى في الهيدر (مش شيت)، فحقله هو الأول في الشجرة —
    // `.last` كان بياخد حقل الكومبوزر فالنص ماكانش بيوصل للبحث خالص.
    await tester.enterText(find.byType(TextField).first, 'كلمة');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('searchMessages:كلمة')), isTrue);
    // البحث بقى شريط في الهيدر: العدّاد بيقول «١ من ١» والرسالة المطابقة
    // ظاهرة في مكانها. (قبل كده كان شيت بقايمة نتايج.)
    expect(find.text('${Ar.number(1)} من ${Ar.number(1)}'), findsOneWidget);
    expect(find.textContaining('كلمة سر'), findsAtLeastNWidgets(1));
    // مؤقت التحديد بيقعد شوية بعد القفزة — بنفرّغه قبل نهاية التست.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('مسح المحادثة بينادي clear_chat وبيعلّم مقروء', (tester) async {
    // قائمة المحادثة بقت ١٠ بنود، وأطول من سطح الاختبار الافتراضي (٨٠٠×٦٠٠)،
    // فآخر بند («مسح الدردشة») بيتزحلق تحت الشاشة. بنكبّر السطح زي
    // تليفون طويل بدل ما نفترض إن كل البنود ظاهرة.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'هتتمسح')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسح الدردشة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();

    // النداء للسيرفر بيتبعت فورًا: مفيش مهلة تراجع لمسح المحادثة (كانت
    // ٦ ثواني، والتوست بيقول «اتمسحت» قبلها — ولو الشاشة اتقفلت في المهلة
    // النداء كان يضيع والسيرفر ما يعرفش).
    expect(repo.cleared.contains('chat-1'), isTrue);
    expect(repo.calls.any((c) => c.startsWith('markRead')), isTrue);
  });

  testWidgets('تغيير اسم المجموعة بينادي renameChat', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    // زي واتساب: الاسم بيتغيّر من شاشة معلومات المجموعة، مش من قائمة
    // المحادثة (ب-١٠ مفيهاش بند «اسم المجموعة»).
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: GroupInfoScreen(
        repository: repo,
        chat: groupChat(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('group-info-more')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعديل الاسم'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, 'شلة تانية');
    await tester.pump();
    // زرار التأكيد في شاشة اسم المجموعة اسمه «موافق».
    await tester.tap(find.text('موافق'));
    await tester.pumpAndSettle();

    expect(repo.renamed['group-1'], 'شلة تانية');
  });

  testWidgets('الخروج من المجموعة بينادي leaveChat', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': []});
    final chat = ChatSummary(
      id: 'group-1',
      type: ChatType.group,
      title: 'الشلة',
      myRole: ChatRole.member,
      seq: 2,
      members: groupChat().members,
    );
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    // زي واتساب: الخروج من شاشة معلومات المجموعة.
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: GroupInfoScreen(repository: repo, chat: chat, me: repo.me),
    ));
    await tester.pumpAndSettle();

    // صف المغادرة في تبويب «الإعدادات» جوه شاشة معلومات المجموعة.
    await tester.tap(find.descendant(
      of: find.byType(TabBar),
      matching: find.text('الإعدادات'),
    ));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('مغادرة المجموعة'));
    await tester.pumpAndSettle();
    // البند اللي كان في قائمة المحادثة اتنقل لشاشة معلومات المجموعة زي
    // واتساب: الصف موجود وفعله متاح.
    expect(find.text('مغادرة المجموعة'), findsOneWidget);
    final GroupRow leaveRow = tester.widget<GroupRow>(
      find.ancestor(
        of: find.text('مغادرة المجموعة'),
        matching: find.byType(GroupRow),
      ),
    );
    expect(leaveRow.onTap, isNotNull,
        reason: 'الخروج متاح من معلومات المجموعة');
    expect(repo.left.contains('group-1'), isFalse);
  });

  testWidgets('تحويل رسالة بينادي الإرسال في محادثة تانية', (tester) async {
    final repo = FakeRepository(
      chats: [directChat(), directChat(id: 'chat-2')],
      messages: {'chat-1': [message(id: 'm1', chatId: 'chat-1', seq: 1, content: 'حوّلني')]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.textContaining('حوّلني'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تحويل');

    // شيت الاختيار: المحادثة الأصلية مستبعدة، والتانية موجودة
    expect(find.text('تحويل لـ'), findsOneWidget);
    final row = find.widgetWithText(CheckboxListTile, 'سارة');
    expect(row, findsOneWidget);
    await tester.tap(row);
    await tester.pumpAndSettle();

    await tester.tap(find.text('حوّل (١)'));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c == 'sendMessage:حوّلني'), isTrue);
    final forwarded = repo.sent.single;
    expect(forwarded.chatId, 'chat-2');
    expect(forwarded.isForwarded, isTrue);
  });

  testWidgets('تحويل ميديا بيعيد استخدام نفس مسار الملف — مفيش رفع تاني', (tester) async {
    const path = 'chat-1/me/photo-1.png';
    final media = ChatMessage(
      id: 'm2',
      chatId: 'chat-1',
      seq: 2,
      senderId: 'friend',
      content: path,
      type: 'file',
      createdAt: DateTime(2026, 12, 20, 10, 31),
      metadata: const <String, dynamic>{
        'path': path,
        'name': 'photo-1.png',
        'mime': 'image/png',
        'size': 2048,
      },
    );
    final repo = FakeRepository(
      chats: [directChat(), directChat(id: 'chat-2')],
      messages: {'chat-1': [media]},
    );
    // الميديا مش بتتحمّل من الشبكة في الهارنس، ففقاعة الملف بتفضل على
    // مؤشر تحميل دوّار — وpumpAndSettle بتستنى أنيميشن مابيخلصش. بنحقن
    // ملف حقيقي صغير بدل الشبكة، فالصورة تتحمّل والمؤشر يقف.
    MediaCache.debugResolver =
        (String path, String? bucket) async => File('test/fixtures/tiny.png');
    addTearDown(() => MediaCache.debugResolver = null);
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.longPress(find.text('photo-1.png'));
    await tester.pumpAndSettle();
    await tapMessageMenuItem(tester, 'تحويل');
    await tester.tap(find.widgetWithText(CheckboxListTile, 'سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حوّل (١)'));
    await tester.pumpAndSettle();

    final forwarded = repo.sent.single;
    expect(forwarded.type, 'file');
    expect(forwarded.metadata?['path'], path, reason: 'نفس الملف في التخزين');
    expect(forwarded.metadata?['mime'], 'image/png');
    expect(forwarded.isForwarded, isTrue);
    // التحويل ما بينادي أي رفع: الإرسال بس
    expect(repo.calls.where((c) => c.startsWith('sendMessage:')).length, 1);
  });

  testWidgets('الرسالة المحوّلة عليها علامة «تم التحويل»', (tester) async {
    final forwarded = ChatMessage(
      id: 'm3',
      chatId: 'chat-1',
      seq: 3,
      senderId: 'friend',
      content: 'وصلت من مكان تاني',
      createdAt: DateTime(2026, 12, 20, 10, 32),
      metadata: const <String, dynamic>{'forwarded': true},
    );
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [forwarded]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(find.text('تم التحويل'), findsOneWidget);
  });
}
