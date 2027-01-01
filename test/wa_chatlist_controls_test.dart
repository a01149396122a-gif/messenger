import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// تدقيق وظيفي لكل كنترول في قائمة الشات والهيدر: كل فحص بيثبت إن
/// الكنترول بيعمل الحاجة الحقيقية، مش شكل.
const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _direct({
  required String id,
  required String uid,
  required String name,
  required String preview,
  int unread = 0,
  int minutes = 5,
}) =>
    ChatSummary(
      id: id,
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 10,
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: uid,
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: preview,
      // تاريخ نسبي مش ثابت: `SmartDateAr` بيعرض وقت للساعة للنهارده،
      // وتاريخ مختصر لليوم اللي فات. التاريخ الثابت (٢٠٢٦-١٢-٢٤) بقى بعد
      // ٦ أيام فالصف بيعرض «٢٤/١٢» مش «٢:٠٠» — والتست كان بيدوّر على «:».
      lastMessageAt:
          DateTime.now().subtract(Duration(minutes: minutes)),
      lastSenderId: uid,
      unreadCount: unread,
    );

FakeRepository _repo({Map<String, List<ChatMessage>>? messages}) => FakeRepository(
      me: _me,
      messages: messages,
      chats: <ChatSummary>[
        _direct(
          id: 'c1',
          uid: 'sara',
          name: 'سارة',
          preview: 'تمام، نتقابل الساعة ٧',
          unread: 2,
        ),
        _direct(id: 'c2', uid: 'mona', name: 'منى', preview: 'ابعتلي الملف'),
        _direct(id: 'c3', uid: 'khaled', name: 'خالد', preview: 'أبشر'),
      ],
    );

Future<FakeRepository> _pump(WidgetTester tester, {FakeRepository? repo}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final r = repo ?? _repo();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: ChatListScreen(
      repository: r,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return r;
}


/// فتح شيت خيارات المحادثة: الضغطة المطولة بقت بتبدأ تحديد متعدد،
/// فالشيت المفرد بقى ورا ⋮ اللي في شريط التحديد (مع صف واحد).
Future<void> _openChatSheet(WidgetTester tester, String name) async {
  await tester.longPress(find.text(name));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // فريم ٠٠٢: الهيدر «واتساب» + كاميرا + ⋮ بس. البروفايل والمحفوظات
  // اتشالوا من الهيدر: المحفوظات في ⋮، والبروفايل من الإعدادات.
  testWidgets('مفيش أيقونة بروفايل ولا محفوظات في الهيدر', (t) async {
    await _pump(t);
    expect(find.byTooltip('بروفايلك'), findsNothing);
    expect(find.byTooltip('المحفوظات'), findsNothing);
    expect(find.byTooltip('دوّر'), findsNothing,
        reason: 'البحث شريط تحت الهيدر مش أيقونة');
    expect(find.byTooltip('خيارات'), findsOneWidget);
  });

  testWidgets('«الرسائل المميزة بنجمة» في ⋮ بتفتح شاشة المحفوظات', (t) async {
    await _pump(t);
    await t.tap(find.byTooltip('خيارات'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(PopupMenuItem<String>, 'الرسائل المميزة بنجمة'));
    await t.pumpAndSettle();
    expect(find.byType(StarredScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('شريط البحث تحت الهيدر بيفتح البحث', (t) async {
    await _pump(t);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('المكالمات من التبويب السفلي', (t) async {
    await _pump(t);
    await t.tap(find.text('المكالمات'));
    await t.pumpAndSettle();
    expect(find.byType(CallHistoryScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('أيقونة البحث بتفتح الحقل والإغلاق بيرجّع القايمة',
      (t) async {
    await _pump(t);
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await t.enterText(find.byType(TextField), 'سارة');
    await t.pumpAndSettle();
    expect(find.text('منى'), findsNothing);
    await t.tap(find.byTooltip('إغلاق البحث'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('منى'), findsOneWidget,
        reason: 'الإغلاق لازم يرجّع القايمة كاملة');
  });

  testWidgets('الكتابة بتفلتر بالتطبيع العربي (ة/ه)', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    // «ساره» بالهاء لازم تلاقي «سارة» بالتاء المربوطة.
    await t.enterText(find.byType(TextField), 'ساره');
    await t.pumpAndSettle();
    // اسم المحادثة بيتظلّل (ArText.matchesIn) فبقى RichText مش Text عادي.
    expect(find.text('سارة', findRichText: true), findsOneWidget,
        reason: 'التطبيع العربي لازم يطابق ساره/سارة');
    expect(find.text('خالد', findRichText: true), findsNothing);
  });

  testWidgets('الحالة الفاضية بتظهر بس لما مفيش نتايج', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'سارة');
    await t.pumpAndSettle();
    // الاسم ممكن يظهر أكتر من مرة (العنوان + الأفاتار)، المهم إنه ظاهر.
    expect(find.text('سارة', findRichText: true), findsWidgets);
    expect(find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'), findsNothing);
    await t.enterText(find.byType(TextField), 'زززز');
    await t.pumpAndSettle();
    expect(find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'), findsOneWidget);
  });

  testWidgets('زر مسح النص بيرجّع القايمة كاملة', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'سارة');
    await t.pumpAndSettle();
    final Finder clear = find.byTooltip('مسح البحث');
    expect(clear, findsOneWidget,
        reason: 'حقل البحث لازم يكون فيه زر مسح زي واتساب');
    await t.tap(clear);
    await t.pumpAndSettle();
    expect(find.text('منى'), findsOneWidget);
    expect(t.widget<TextField>(find.byType(TextField)).controller?.text, '');
  });

  testWidgets('صف المحادثة بيفتح المحادثة الصح', (t) async {
    await _pump(t);
    await t.tap(find.text('منى'));
    await t.pumpAndSettle();
    final ChatScreen screen = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(screen.chat.id, 'c2');
  });

  testWidgets('الضغط المطول بيفتح منيو المحادثة', (t) async {
    await _pump(t);
    await _openChatSheet(t, 'منى');
    // البند الحقيقي في منيو المحادثة (مش «كتم» المجردة) — وله قائمة فرعية.
    expect(find.text('كتم الإشعارات'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('الشارة والوقت من البيانات الحقيقية', (t) async {
    await _pump(t);
    expect(find.text('٢'), findsOneWidget, reason: 'شارة غير المقروء = 2');
    // صف «سارة»: آخر رسالة ٢:٠٠ ناقص ٥ دقايق → وقت، وصف «خالد» ٢:٠٠ ناقص ٥.
    expect(find.textContaining(':' ), findsWidgets);
  });

  testWidgets('زر المحادثة الجديدة بيفتح الشيت', (t) async {
    await _pump(t);
    await t.tap(find.byKey(const Key('new_chat_fab')));
    await t.pumpAndSettle();
    expect(find.text('محادثة جديدة'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('نتيجة بحث رسالة بتفتح المحادثة الصح على الرسالة', (t) async {
    final ChatMessage m = ChatMessage(
      id: 'm42',
      chatId: 'c2',
      seq: 4,
      senderId: 'mona',
      content: 'الفاتورة وصلت خلاص',
      createdAt: DateTime(2026, 12, 24, 1, 30),
    );
    final FakeRepository repo = _repo(messages: <String, List<ChatMessage>>{
      'c2': <ChatMessage>[m],
    });
    await _pump(t, repo: repo);
    await t.tap(find.byKey(const Key('chat_search_bar')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'الفاتورة');
    await t.pumpAndSettle(const Duration(milliseconds: 600));
    await t.pumpAndSettle();
    // نتيجة الرسالة بتترسم RichText (HighlightedText)، مش Text عادي.
    final Finder hit = find.byWidgetPredicate((Widget w) =>
        w is RichText && w.text.toPlainText().contains('الفاتورة وصلت'));
    expect(hit, findsWidgets, reason: 'نتيجة الرسالة لازم تظهر');
    await t.tap(hit.first);
    await t.pumpAndSettle();
    final ChatScreen screen = t.widget<ChatScreen>(find.byType(ChatScreen));
    expect(screen.chat.id, 'c2');
    expect(screen.initialMessageId, 'm42');
    // الـdebounce بتاع البحث (٤٠٠ms) بيفضل معلّق بعد القفل، واختبار فلاتر
    // بيعتبر أي Timer معلّق فشل. بنسيبه يخلص.
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
  });
}
