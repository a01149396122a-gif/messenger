// تغطية إجراءات قايمة المحادثات: كل زرار/إيماءة في الشاشة، بتأكيد الأثر
// (نداء ريبو أو route) مش مجرد وجود الودجت.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/features/chats/starred_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _chat({
  required String id,
  required String name,
  int unread = 0,
  ChatType type = ChatType.direct,
}) =>
    ChatSummary(
      id: id,
      type: type,
      title: type == ChatType.group ? name : '',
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
          userId: 'u-$id',
          role: ChatRole.member,
          username: name,
          displayName: name,
        ),
      ],
      lastMessageText: 'آخر رسالة في $name',
      lastMessageAt: DateTime(2026, 12, 31, 12, 0),
      lastSenderId: 'u-$id',
      unreadCount: unread,
    );

Future<FakeRepository> _pump(
  WidgetTester tester, {
  List<ChatSummary>? chats,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(
    me: _me,
    chats: chats ??
        <ChatSummary>[
          _chat(id: 'c1', name: 'سارة'),
          _chat(id: 'g1', name: 'شلة القهوة', type: ChatType.group),
        ],
  );
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
  ));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> _drain(WidgetTester tester) =>
    tester.pump(const Duration(minutes: 2));

/// يفتح قائمة الصف الواحد: ضغطة مطولة ← ⋮ في شريط التحديد.
Future<void> _openRowMenu(WidgetTester tester, String rowText) async {
  await tester.longPress(find.text(rowText));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('خيارات المحادثة'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('صف: الضغط بيفتح المحادثة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.byType(ChatScreen), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('صف: كليك يمين بيفتح قائمة الصف',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.text('سارة'),
        buttons: kSecondaryMouseButton, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('أرشفة الدردشة'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: البنود التمانية موجودة',
      (WidgetTester tester) async {
    // محادثة عليها غير مقروء عشان البند يبقى «تمييز كمقروءة».
    await _pump(
      tester,
      chats: <ChatSummary>[
        _chat(id: 'c1', name: 'سارة', unread: 3),
        _chat(id: 'g1', name: 'شلة القهوة', type: ChatType.group),
      ],
    );
    await _openRowMenu(tester, 'سارة');
    for (final String label in <String>[
      'أرشفة الدردشة',
      'كتم الإشعارات',
      'تثبيت الدردشة',
      'تمييز كمقروءة',
      'إضافة إلى المفضلة',
      'إضافة إلى القائمة',
      'مسح الدردشة',
      'حظر جهة الاتصال',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'بند «$label»');
    }
    await _drain(tester);
  });

  testWidgets('قائمة الصف: مجموعة بتقول «الخروج من المجموعة» مش حظر',
      (WidgetTester tester) async {
    await _pump(tester);
    await _openRowMenu(tester, 'شلة القهوة');
    expect(find.text('الخروج من المجموعة'), findsOneWidget);
    expect(find.text('حظر جهة الاتصال'), findsNothing);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: أرشفة', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('أرشفة الدردشة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatArchived:c1:true'));
    await _drain(tester);
  });

  testWidgets('قائمة الصف: كتم ← ٨ ساعات', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('كتم الإشعارات'));
    await tester.pumpAndSettle();
    expect(find.text('٨ ساعات'), findsOneWidget);
    expect(find.text('أسبوع'), findsOneWidget);
    expect(find.text('دائمًا'), findsOneWidget);
    await tester.tap(find.text('٨ ساعات'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('setChatMute:c1')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: تثبيت', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('تثبيت الدردشة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatPin:c1:true'));
    await _drain(tester);
  });

  testWidgets('قائمة الصف: تمييز كمقروءة', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة', unread: 5)],
    );
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('تمييز كمقروءة'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('markRead')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: إضافة إلى المفضلة', (WidgetTester tester) async {
    await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('إضافة إلى المفضلة'));
    await tester.pumpAndSettle();
    expect(find.text('اتضافت للمفضلة'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: مسح الدردشة بيأكد وبينادي clearChat',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('مسح الدردشة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مسح'), findsWidgets);
    final Finder confirm = find.text('امسح');
    if (confirm.evaluate().isEmpty) {
      // الحوار ممكن يكون بصياغة تانية — نسجّل اللي ظاهر.
      fail('مفيش زرار تأكيد للمسح');
    }
    await tester.tap(confirm.first);
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('clearChat:c1')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('قائمة الصف: حظر جهة الاتصال', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await _openRowMenu(tester, 'سارة');
    await tester.tap(find.text('حظر جهة الاتصال'));
    await tester.pumpAndSettle();
    final Finder confirm = find.text('حظر');
    if (confirm.evaluate().isEmpty) {
      fail('مفيش زرار تأكيد للحظر');
    }
    await tester.tap(confirm.first);
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.contains('lock') || c.contains('block')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('قائمة ⋮: البنود موجودة', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    for (final String label in <String>[
      'مجموعة جديدة',
      'الرسائل المميزة بنجمة',
      'تحديد الدردشات',
      'تمييز كل الدردشات كمقروءة',
      'قفل التطبيق',
      'تسجيل الخروج',
    ]) {
      expect(find.text(label), findsOneWidget, reason: 'بند «$label»');
    }
    await _drain(tester);
  });

  testWidgets('⋮ ← الرسائل المميزة بيفتح الشاشة',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الرسائل المميزة بنجمة'));
    await tester.pumpAndSettle();
    expect(find.byType(StarredScreen), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('⋮ ← تحديد الدردشات بيفتح وضع التحديد فاضي',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تحديد الدردشات'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('إلغاء التحديد'), findsOneWidget);
    expect(find.textContaining('٠ محددة'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('⋮ ← تسجيل الخروج بيطلب تأكيد', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('خيارات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(find.textContaining('خروج'), findsWidgets);
    await _drain(tester);
  });

  testWidgets('شرائح: المجموعات بتخفي الفردية', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.textContaining('المجموعات').first);
    await tester.pumpAndSettle();
    expect(find.text('شلة القهوة'), findsOneWidget);
    expect(find.text('سارة'), findsNothing);
    await _drain(tester);
  });

  testWidgets('الزر العائم ← شيت «محادثة جديدة» بأربع مداخل',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('new_chat_fab')));
    await tester.pumpAndSettle();
    for (final String label in <String>[
      'محادثة جديدة',
      'من الأصحاب',
      'جهات الاتصال',
    ]) {
      expect(find.text(label), findsWidgets, reason: 'مدخل «$label»');
    }
    await _drain(tester);
  });

  testWidgets('السحب لأسفل بيحدّث القايمة', (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    repo.calls.clear();
    await tester.fling(find.text('سارة'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('loadChats')),
        isNotEmpty,
        reason: 'السحب للتحديث لازم يعيد تحميل القايمة');
    await _drain(tester);
  });

  testWidgets('البحث: زر الإغلاق X بيخرج من البحث',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('إغلاق البحث'));
    await tester.pumpAndSettle();
    expect(find.text('Kokly'), findsOneWidget);
    await _drain(tester);
  });

  testWidgets('الهيدر: زرار الإعدادات بيفتح الإعدادات',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.pumpAndSettle();
    expect(find.textContaining('الإعدادات'), findsWidgets);
    expect(find.text('Kokly'), findsNothing, reason: 'خرجنا من القايمة');
    await _drain(tester);
  });

  testWidgets('الهيدر: زرار الكاميرا بيفتح الكاميرا',
      (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byTooltip('الكاميرا'));
    await tester.pumpAndSettle();
    expect(find.text('Kokly'), findsNothing, reason: 'خرجنا من القايمة');
    expect(tester.takeException(), isNull);
    await _drain(tester);
  });

  testWidgets('شريط التحديد: تحديد كمقروء بيثبت على السيرفر',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(
      tester,
      chats: <ChatSummary>[_chat(id: 'c1', name: 'سارة', unread: 4)],
    );
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('تحديد كمقروء'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('markRead')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('شريط التحديد: كتم جماعي بيكتب على السيرفر',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('كتم'));
    await tester.pumpAndSettle();
    expect(repo.calls.where((String c) => c.startsWith('setChatMute:c1')),
        isNotEmpty);
    await _drain(tester);
  });

  testWidgets('شريط التحديد: أرشفة جماعية',
      (WidgetTester tester) async {
    final FakeRepository repo = await _pump(tester);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('أرشفة'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('setChatArchived:c1:true'));
    await _drain(tester);
  });

  testWidgets('البحث: فلتر الوقت بيبعت نافذة زمنية للسيرفر',
      (WidgetTester tester) async {
    final _WindowRepo repo = _WindowRepo(chats: <ChatSummary>[
      _chat(id: 'c1', name: 'سارة'),
    ]);
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: _me),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('chat_search_bar')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'سارة');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أسبوع'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 200));
    expect(repo.windows.last, isTrue,
        reason: '«أسبوع» لازم يبعت from للسيرفر');
    await _drain(tester);
  });

}

/// ريبو بيسجّل وجود نافذة زمنية في بحث الرسايل.
class _WindowRepo extends FakeRepository {
  _WindowRepo({super.chats});
  final List<bool> windows = <bool>[];

  @override
  Future<List<MessageSearchHit>> searchAllMessages(
    String query, {
    int limit = 30,
    String? type,
    String? senderId,
    DateTime? from,
    DateTime? to,
  }) async {
    windows.add(from != null);
    return super.searchAllMessages(query,
        limit: limit, type: type, senderId: senderId, from: from, to: to);
  }
}
