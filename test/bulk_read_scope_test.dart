// «تحديد كمقروء» مابيمسحش تاريخ المحادثة محليًا، وعدّاد شريحة «غير مقروءة»
// بيمشي على نفس نطاق القايمة.
//
// العيوب اللي التست ده بيحرسها (مراجعة خارجية على كود ٣٢٧/٣٢٨):
// ١) `_bulkMarkRead` كان بينادي `_forgetClearedPreview` — يعني «تحديد
//    كمقروء» بيفضّي معاينة الكاش ويسجّل `cleared_seq` محليًا، فالمحادثة
//    تبان فاضية عند المستخدم.
// ٢) `_chipCount` كان بيجمع كل `_chats` بما فيها المؤرشفة والمقفولة،
//    والقايمة بتخفيها — رقم بيخالف اللي المستخدم شايفه.
//
// flutter test test/bulk_read_scope_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(String id, String friendName, {int unread = 2}) => ChatSummary(
      id: id,
      type: ChatType.direct,
      title: friendName,
      myRole: ChatRole.member,
      seq: 10,
      myLastReadSeq: 10 - unread,
      unreadCount: unread,
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 27, 19),
      members: <ChatMemberInfo>[
        const ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend-$id',
            role: ChatRole.member,
            username: 'sara$id',
            displayName: friendName),
      ],
    );

Future<void> open(WidgetTester tester, List<ChatSummary> chats) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final repo = FakeRepository(chats: chats);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
  ));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

Future<bool> hasClearedMark(String chatId) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs
      .getKeys()
      .any((String k) => k.startsWith('clr_v1_') && k.endsWith(chatId));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('«تحديد كمقروء» مابيسجّلش cleared_seq ومابيفضّيش المحادثة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await open(tester, <ChatSummary>[row('c1', 'خالد')]);

    await tester.longPress(find.text('خالد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('تحديد كمقروء'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(await hasClearedMark('c1'), isFalse,
        reason: '«تحديد كمقروء» علّم المحادثة ممسوحة محليًا');
  });

  testWidgets('عدّاد «غير مقروءة» مابيعدّش المؤرشفة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await open(tester, <ChatSummary>[
      row('c1', 'خالد', unread: 2),
      row('c2', 'سارة', unread: 3),
    ]);

    // نأرشف «سارة»: ضغطة مطولة → تحديد → «أرشفة» في هيدر التحديد.
    await tester.longPress(find.text('سارة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byTooltip('أرشفة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // العدد الظاهر على الشريحة = مجموع غير المقروء للظاهر بس. قبل الإصلاح
    // كان بيجمع الاتنين.
    expect(find.text('غير مقروءة ٥'), findsNothing,
        reason: 'العدّاد لسه بيجمع كل المحادثات');
    // الظاهر بس: «خالد» عندها ٢.
    expect(find.text('غير مقروءة ٢'), findsWidgets,
        reason: 'العدّاد مش محسوب على الظاهر');
    await tester.pump(const Duration(minutes: 2));
  });
}
