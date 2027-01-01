import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// الجدول الوظيفي لقائمة الشات: كل عنصر بيتداس فعلًا وبنشوف بيعمل إيه.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

ChatSummary _direct(String id, String uid, String name, String preview,
        {int unread = 0}) =>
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
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: uid,
            role: ChatRole.member,
            username: name,
            displayName: name),
      ],
      lastMessageText: preview,
      lastMessageAt: DateTime(2026, 12, 24, 2, 0),
      lastSenderId: uid,
      unreadCount: unread,
    );

Future<FakeRepository> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(me: _me, chats: <ChatSummary>[
    _direct('c1', 'sara', 'سارة', 'تمام، نتقابل الساعة ٧', unread: 2),
    _direct('c2', 'mona', 'منى', 'ابعتلي الملف'),
  ]);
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
      repository: repo,
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
  return repo;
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

  testWidgets('H1 الهيدر: البحث بيفتح حقل وبيقفل', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('ابحث').first);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق البحث'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('H2 ⋮ فيها ست بنود بترتيب واتساب (ب-٧)',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    for (final String item in <String>[
      'مجموعة جديدة',
      'الرسائل المميزة بنجمة',
      'تحديد الدردشات',
      'تمييز كل الدردشات كمقروءة',
      'قفل التطبيق',
      'تسجيل الخروج',
    ]) {
      expect(find.widgetWithText(PopupMenuItem<String>, item), findsOneWidget,
          reason: 'عنصر ⋮: $item');
    }
    expect(find.text('مجتمع جديد'), findsNothing,
        reason: 'مفيش شاشة مجتمعات');
  });

  testWidgets('H2ب الإعدادات بقت أيقونة في الهيدر مش بند في ⋮',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('H3 الهيدر: كاميرا + ⋮ بس والبحث شريط تحته',
      (WidgetTester tester) async {
    await _pump(tester);
    expect(find.byIcon(Icons.more_vert), findsOneWidget);
    expect(find.byTooltip('الكاميرا'), findsOneWidget,
        reason: 'الكاميرا بقى ليها شاشة');
    expect(find.byTooltip('بروفايلك'), findsNothing);
    expect(find.byTooltip('دوّر'), findsNothing, reason: 'البحث بقى شريط');
    expect(find.text('ابحث'), findsWidgets, reason: 'شريط البحث تحت الهيدر');
  });

  testWidgets('R1 الصف: الدوسة بتفتح المحادثة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
  });

  testWidgets('R2 الصف: الضغط المطول بيفتح إجراءات فيها كل الأوامر',
      (WidgetTester tester) async {
    await _pump(tester);
    // «سارة» عليها رسايل غير مقروءة فبيظهر «تحديد كمقروء».
    await _openChatSheet(tester, 'سارة');
    for (final String label in <String>[
      'تمييز كمقروءة',
      'كتم الإشعارات',
      'تثبيت الدردشة',
      'أرشفة الدردشة',
      'مسح الدردشة',
    ]) {
      expect(find.widgetWithText(PopupMenuItem<String>, label), findsOneWidget,
          reason: 'الإجراء: $label');
    }
  });

  testWidgets('R3 الصف: التثبيت بينفّذ فعل حقيقي', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await _openChatSheet(tester, 'منى');
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'تثبيت الدردشة'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('setChatPin')), isTrue,
        reason: 'النداء وصل للمخزن');
    expect(find.byIcon(Icons.push_pin_rounded), findsWidgets,
        reason: 'أيقونة التثبيت ظهرت على الصف');
  });

  testWidgets('R4 الصف: الكتم بينفّذ فعل حقيقي', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await _openChatSheet(tester, 'منى');
    // «كتم الإشعارات» قائمة فرعية (ب-١٠): بنفتحها وبنختار المدة.
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'كتم الإشعارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, '٨ ساعات'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.contains('Mute') || c.contains('mute')),
        isTrue);
  });

  testWidgets('R5 الصف: الأرشفة بتشيله من القايمة', (WidgetTester tester) async {
    await _pump(tester);
    await _openChatSheet(tester, 'منى');
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'أرشفة الدردشة'));
    await tester.pumpAndSettle();
    expect(find.text('منى'), findsNothing, reason: 'اتأرشف وخرج من القايمة');
  });

  testWidgets('R6 الصف: السوايب موجود', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.byType(Dismissible), findsWidgets,
        reason: 'كل صف بيسحب يمين (أرشفة) وشمال (كتم)');
  });

  testWidgets('F1 شرائح الفلاتر موجودة', (WidgetTester tester) async {
    await _pump(tester);
    expect(find.textContaining('غير مقروءة'), findsOneWidget);
    expect(find.textContaining('المجموعات'), findsOneWidget);
  });

  testWidgets('N1 زر الشات الجديد بيفتح شيت محادثة جديدة',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('محادثة جديدة'));
    await tester.pumpAndSettle();
    expect(find.text('محادثة جديدة'), findsWidgets);
  });

  testWidgets('S1 نتيجة بحث الرسالة بتوديك للمحادثة', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.text('ابحث').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'نتقابل');
    // البحث بيتبعت بعد debounce ٤٠٠ms.
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(
      repo.calls.any((String c) => c.startsWith('searchAllMessages')),
      isTrue,
      reason: 'البحث بيروح للسيرفر مش فلتر محلي',
    );
  });

  testWidgets('R7 مسح المحادثة بينفّذ clearChat', (WidgetTester tester) async {
    final repo = await _pump(tester);
    await _openChatSheet(tester, 'منى');
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'مسح الدردشة'));
    await tester.pumpAndSettle();
    // فيه تأكيد قبل المسح.
    final Finder confirm = find.textContaining('امسح');
    if (confirm.evaluate().isNotEmpty) {
      await tester.tap(confirm.last);
      await tester.pumpAndSettle();
    }
    expect(repo.calls.any((String c) => c.startsWith('clearChat')), isTrue);
  });

  testWidgets('H4 «تمييز كل الدردشات كمقروءة» بتعلّم المحادثات مقروءة',
      (WidgetTester tester) async {
    final repo = await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'تمييز كل الدردشات كمقروءة'));
    await tester.pumpAndSettle();
    expect(repo.calls.any((String c) => c.startsWith('markRead')), isTrue,
        reason: 'النداء وصل للمخزن');
    // الشارة بتختفي بعد ما السيرفر يرجّع العدد صفر؛ المستودع الوهمي مش
    // بيطبّق markRead، فبنتأكد من النداء + رسالة التأكيد.
    expect(find.text('اتعلّمت مقروءة'), findsOneWidget);
  });
}
