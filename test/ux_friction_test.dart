// احتكاك الاستخدام: الاختبارات دي بتمنع رجوع الأعطال اللي بتخلي
// المستخدم يتضايق أو يحتار — صف بيدوس عليه مفيش حاجة بتحصل، حوار
// بيقفل من غير ما يقول ليه، رسالة خطأ مش موجودة، أو خطوة زيادة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/features/chat/search_messages_sheet.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

Widget app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

/// ضغطة مطولة على محادثة بقت بتدخل وضع التحديد (زي واتساب)، وشيت الخيارات
/// بقى ورا زرار ⋮ «خيارات المحادثة» في هيدر التحديد (chat_list_screen.dart:2821).
/// الدالة دي بتوصّل الاختبار للشيت من غير ما تكرر الخطوتين في كل تست.
Future<void> openChatActions(WidgetTester tester, String title) async {
  if (find.byTooltip('خيارات المحادثة').evaluate().isEmpty) {
    await tester.longPress(find.text(title));
    await tester.pumpAndSettle();
  }
  final more = find.byTooltip('خيارات المحادثة').evaluate().isNotEmpty
      ? find.byTooltip('خيارات المحادثة')
      : find.byIcon(Icons.more_vert);
  if (more.evaluate().isNotEmpty) {
    await tester.tap(more.first);
    await tester.pumpAndSettle();
  }
}

/// بعد إجراء من شيت الخيارات، وضع التحديد بيفضل شغّال (الشيت مش بيقفل
/// التحديد). الهيدر العادي (زرار الأرشيف مثلاً) مش بيبان وإنت في وضع
/// التحديد، فبنقفل التحديد صريح زي ما المستخدم بيعمل.
Future<void> exitSelection(WidgetTester tester) async {
  final close = find.byTooltip('إلغاء التحديد');
  if (close.evaluate().isNotEmpty) {
    await tester.tap(close.first);
    await tester.pumpAndSettle();
  }
}

/// أول فتحة للتطبيق بتطلع سؤال إعفاء البطارية؛ بنقفله عشان نوصل للشاشة.
Future<void> settleHome(WidgetTester tester) async {
  await tester.pumpAndSettle();
  final later = find.text('مش دلوقتي');
  if (later.evaluate().isNotEmpty) {
    await tester.tap(later);
    await tester.pumpAndSettle();
  }
}

/// محادثة فردية عليها رسايل مش مقروءة.
ChatSummary unreadChat({int unread = 2, int seq = 3}) => ChatSummary(
      id: 'chat-1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: seq,
      myLastReadSeq: seq - unread,
      unreadCount: unread,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.owner,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 21, 12),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('إنشاء المجموعة بقى شاشة اختيار مش حوار اسمين',
      (tester) async {
    // الحوار القديم (اسم + أسماء مستخدمين بفواصل) اتشال وبقى شاشة:
    // اختيار أعضاء من القايمة، بعدين الاسم والصورة. اللي بيتأكد هنا إن
    // الفتحة بتوصل للشاشة الصح، وإن الشاشة ما بتنشئش مجموعة من غير
    // أعضاء — والتفاصيل كلها في `new_group_flow_test.dart`.
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);
    final groupsBefore =
        repo.calls.where((c) => c.startsWith('createGroupChat:')).length;

    await tester.tap(find.byIcon(Icons.chat_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مجموعة جديدة'));
    await tester.pumpAndSettle();

    // الشاشة فتحت: عنوانها + حقل البحث عن عضو.
    expect(find.text('مجموعة جديدة'), findsWidgets);
    expect(find.text('اسم أو @يوزرنيم'), findsOneWidget);

    // مفيش أعضاء: دايرة «التالي» معطّلة (`new-group-next`)، وخطوة الاسم
    // اللي فيها «إنشاء» مش بتفتح، فمفيش أي إنشاء بيحصل. الزرار بقى دايرة
    // زي واتساب (`new_group_screen.dart:_nextBar`) مش `FilledButton`.
    final InkWell next =
        tester.widget<InkWell>(find.byKey(const Key('new-group-next')));
    expect(next.onTap, isNull, reason: '«التالي» معطّل من غير أعضاء');
    expect(find.text('إنشاء'), findsNothing,
        reason: 'خطوة الاسم مش بتفتح من غير أعضاء');
    expect(
      repo.calls.where((c) => c.startsWith('createGroupChat:')).length,
      groupsBefore,
    );
  });

  testWidgets('الرسالة المحفوظة صفها بيفتح مش صف ميت', (tester) async {
    final saved =
        message(id: 'm-1', chatId: 'chat-1', seq: 2, content: 'رسالة محفوظة');
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[saved],
      },
    )..starred.add('m-1');
    await tester.pumpWidget(app(StarredScreen(repository: repo, me: repo.me)));
    await tester.pumpAndSettle();
    expect(find.text('رسالة محفوظة'), findsOneWidget);

    // الصف بيفتح المحادثة اللي فيها الرسالة — قبل كده كان الدوس عليه
    // مبيعملش أي حاجة خالص.
    final row = tester.widget<ListTile>(find.byType(ListTile).first);
    expect(row.onTap, isNotNull);
  });

  testWidgets('الضغطة المطولة على المحادثة بتعرض الخيارات وتحدد كمقروء',
      (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[unreadChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);
    expect(find.text('٢'), findsOneWidget);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    // نصوص ك-١: «تمييز كمقروءة» · «كتم الإشعارات» · «تثبيت الدردشة» ·
    // «مسح الدردشة».
    expect(find.text('تمييز كمقروءة'), findsOneWidget);
    expect(find.text('كتم الإشعارات'), findsOneWidget);
    expect(find.text('تثبيت الدردشة'), findsOneWidget);
    expect(find.text('مسح الدردشة'), findsOneWidget);

    await tester.tap(find.text('تمييز كمقروءة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('markRead:3'));
    expect(find.text('٢'), findsNothing);
  });

  testWidgets('الكتم والتثبيت من القايمة بينادوا الريبو', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    // «كتم الإشعارات» قائمة فرعية (ب-١٠): بنفتحها وبنختار المدة.
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('٨ ساعات'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatMute:chat-1'));
    // علامة الكتم بانت في الصف على طول (الموجة الذهبية غيّرت الأيقونة
    // لسماعة مشطوبة).
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء الكتم'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.tap(find.text('تثبيت الدردشة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatPin:chat-1:true'));
  });

  testWidgets('كتم دائم بيتكتب بتاريخ بعيد في نفس العمود', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    // «كتم الإشعارات» قائمة فرعية (ب-١٠) وفيها «دائمًا».
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('دائمًا'), findsOneWidget);
    await tester.tap(find.text('دائمًا'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatMute:chat-1'));
    // العلامة بانت في الصف على طول، والكتم بيفضل مفتوح مش بيقفل بعد ٨ ساعات.
    expect(find.byIcon(Icons.volume_off_rounded), findsOneWidget);
    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('إلغاء الكتم'), findsOneWidget);
    expect(find.text('اكتم دائماً'), findsNothing);
  });

  testWidgets('شيت الخيارات بيسع على شاشة ٣٢٠ وبخط كبير', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    // الشيت بيتسكرول، فمفيش بند بيتقص ولا الشاشة بتطفح.
    expect(find.text('مسح الدردشة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('مسح المحادثة من القايمة بيسأل الأول وبعدها بينفذ',
      (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('مسح الدردشة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مسح الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('تمسح المحادثة؟'), findsOneWidget);

    await tester.tap(find.text('امسح'));
    await tester.pumpAndSettle();
    expect(repo.cleared, contains('chat-1'));
  });

  testWidgets('الأرشفة بتخفي المحادثة وترجعها', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);
    expect(find.text('سارة'), findsOneWidget);
    // مفيش زرار أرشيف قبل ما يكون فيه حاجة مؤرشفة.
    expect(find.byTooltip('المؤرشفة'), findsNothing);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatArchived:chat-1:true'));
    // اختفت من القايمة الرئيسية والمجموعة لسه.
    expect(find.text('سارة'), findsNothing);
    expect(find.text('الشلة'), findsOneWidget);
    await exitSelection(tester);

    // زرار الأرشيف بان، وبيفتح شاشة المؤرشفة.
    await tester.tap(find.byTooltip('المؤرشفة'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('الشلة'), findsNothing);

    // الرجوع من الأرشيف.
    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('إلغاء الأرشفة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء الأرشفة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatArchived:chat-1:false'));
    expect(find.text('مفيش محادثات مؤرشفة'), findsOneWidget);

    // رجوع للقايمة الرئيسية: الأرشيف بقى مفتاح في نفس الهيدر (مفيش شاشة
    // منفصلة ولا زرار رجوع)، وجوّه الأرشيف نفس الزرار tooltip بتاعه
    // «رجّعها للقايمة» (chat_list_screen.dart:3306)، فبنقلبه بيه.
    // الرجوع من الأرشيف: الحالة الفاضية فيها طريق خروج صريح
    // «ارجع للمحادثات» (وزرار الهيدر بقى «الأرشيف» شريحة في الفلاتر).
    await tester.tap(find.text('ارجع للمحادثات'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('بحث المحادثة بيفلتر الوسائط من غير كلمة', (tester) async {
    final image = ChatMessage(
      id: 'm-img',
      chatId: 'chat-1',
      seq: 4,
      senderId: 'friend',
      content: '',
      type: 'image',
      createdAt: DateTime(2026, 12, 21, 11),
    );
    final text = message(id: 'm-txt', chatId: 'chat-1', seq: 3, content: 'كلام');
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[text, image],
      },
    );
    await tester.pumpWidget(app(Scaffold(
      body: SearchMessagesSheet(repository: repo, chatId: 'chat-1'),
    )));
    await tester.pumpAndSettle();

    // من غير كلمة ومن غير فلتر: مفيش نتايج، بس الشاشة بتقول تعمل إيه.
    expect(find.text('دوّر في المحادثة'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'صور'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('chatMediaMessages:chat-1'));
    // الصورة ظهرت، والرسالة النصية اتشالت بالفلتر.
    expect(find.byType(ListTile), findsOneWidget);
    expect(find.text('كلام'), findsNothing);
  });

  testWidgets('تمييز كغير مقروءة بيرجّع الشارة', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);
    expect(find.text('١'), findsNothing);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    expect(find.text('تمييز كغير مقروءة'), findsOneWidget);
    await tester.tap(find.text('تمييز كغير مقروءة'));
    await tester.pumpAndSettle();

    // الشارة بترجع، ومفيش نداء سيرفر: علامة القراءة عند الطرف التاني
    // ماينفعش ترجع لورا.
    expect(find.text('١'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('markUnread')), isEmpty);
    expect(repo.calls.where((c) => c.startsWith('markRead')), isEmpty);
  });

  testWidgets('وصف المجموعة بيظهر وبيتعدل من الأدمن', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[groupChat()]);
    repo.descriptions['group-1'] = 'شلة الشغل';
    await tester.pumpWidget(app(GroupInfoScreen(
      repository: repo,
      chat: groupChat(),
      me: repo.me,
    )));
    await tester.pumpAndSettle();

    expect(find.text('شلة الشغل'), findsOneWidget);

    // تعديل الوصف بقى من ⋮ «المزيد» في هيدر معلومات المجموعة
    // (group_info_screen.dart:1720)، والحوار نفسه عنوانه «وصف المجموعة».
    await tester.tap(find.byTooltip('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تعديل الوصف'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'شلة الشغل والقهوة');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('setChatDescription:group-1'));
    expect(find.text('شلة الشغل والقهوة'), findsOneWidget);
  });

  testWidgets('كل المحادثات مؤرشفة: الشاشة بتقول كده مش فاضية', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await openChatActions(tester, 'سارة');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();

    expect(find.text('كل محادثاتك في الأرشيف'), findsOneWidget);
    await tester.tap(find.text('افتح الأرشيف'));
    await tester.pumpAndSettle();
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('بحث فاضي فيه طريق خروج', (tester) async {
    final repo = FakeRepository(chats: <ChatSummary>[directChat(), groupChat()]);
    await tester.pumpWidget(app(ChatListScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      statusRepository: FakeStatusRepository(),
    )));
    await settleHome(tester);

    await tester.tap(find.byIcon(Icons.search_rounded));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'كلمة مش موجودة');
    await tester.pumpAndSettle();
    expect(find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'), findsOneWidget);

    await tester.tap(find.text('امسح البحث'));
    await tester.pumpAndSettle();
    // البحث رجع فاضي والقايمة رجعت.
    expect(find.text('لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل'), findsNothing);
    expect(find.text('سارة'), findsOneWidget);
    // «امسح البحث» بيمسح النص وبيسيب وضع البحث مفتوح — قرار مكتوب في
    // `chat_list_screen.dart:657`: المستخدم بيمسح عشان يكتب تاني، مش عشان
    // يقفل الشريط. القفل من زرار الرجوع.
    expect(find.byType(TextField), findsOneWidget,
        reason: 'شريط البحث بيفضل مفتوح بعد المسح');
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller?.text ??
          '',
      isEmpty,
      reason: 'النص اتمسح',
    );
  });

  testWidgets('الإعدادات: مفيش صف «اللغة» بلا إجراء', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(SettingsScreen(
        repository: repo, auth: AuthService(), me: repo.me)));
    await tester.pumpAndSettle();

    // «اللغة» اتشالت من الإعدادات عن قصد: التطبيق عربي بس، والصف كان
    // شكله إعداد من غير أي إجراء (settings_screen.dart:836). الاختبار
    // بيحرس القرار: الصف ميرجعش كزينة، ومفيش شاشة لغة فاضية.
    expect(find.text('اللغة'), findsNothing);
    expect(find.text('العربية فقط حاليًا'), findsNothing);
    expect(find.text('اللغة الوحيدة المتاحة حاليًا'), findsNothing);
    expect(find.text('الإعدادات'), findsOneWidget);
  });

    testWidgets('الإشعارات: مفيش أدوات تشخيص للمطور', (tester) async {
    await tester.pumpWidget(app(const NotificationsSettingsScreen()));
    await tester.pumpAndSettle();

    expect(find.text('قياس التأخير'), findsNothing);
    expect(find.text('آخر إشعار'), findsNothing);
    expect(find.text('قياس تأخير الإشعارات'), findsNothing);
    // الشاشة مش كلها مبنية مرة واحدة: قسم «الإشعارات في الخلفية» تحت
    // الطية، فلازم ننزل له قبل ما نتأكد إنه مش مكرر.
    await tester.scrollUntilVisible(find.text('الإشعارات في الخلفية'), 200);
    await tester.pumpAndSettle();
    // عنوان القسم مش مكرر بنفس نص الصف.
    expect(find.text('الإشعارات في الخلفية'), findsOneWidget);
    expect(find.text('مش بتوصلك إشعارات؟'), findsOneWidget);
  });
}
