// CHAT-024: التحديث الصامت بيستبدل الصفحات المحمّلة بلقطة الإقلاع.
//
// العيب من الكود: `_load` بيبني القايمة من `bootSnapshot().chats` (سقفها
// `kBootSnapshotRowCap = 10`) أو من صفحة واحدة، وبعدها `_chats = chats`
// استبدال كامل. يعني مستخدم حمّل صفحتين (١٠٠ صف) ومسك يمرّر، أول تحديث
// صامت (سحب للتحديث، رجوع للتطبيق، حدث realtime) بيرجّع القايمة ١٠ صفوف
// والباقي «يختفي» لحد ما يمرّر تاني.
//
// الاختبار بيقيس عدد صفوف القايمة نفسه (`itemCount`) قبل وبعد التحديث، مش
// صف معيّن ظاهر: الصفوف بره الشاشة مش بتبني أصلًا، فوجودها في الشجرة
// مش مقياس.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(int i) => ChatSummary(
      id: 'c$i',
      type: ChatType.group,
      title: 'فريق $i',
      myRole: ChatRole.owner,
      seq: i,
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
      lastMessageText: 'آخر رسالة $i',
      lastMessageAt: DateTime(2026, 12, 20, 12).subtract(Duration(minutes: i)),
    );

/// عدد صفوف القايمة الرئيسية زي ما الـListView شايفها.
int listRowCount(WidgetTester tester) {
  final ListView list = tester.widget<ListView>(find.byType(ListView).first);
  final SliverChildDelegate delegate = list.childrenDelegate;
  if (delegate is SliverChildBuilderDelegate) {
    return delegate.childCount ?? -1;
  }
  if (delegate is SliverChildListDelegate) {
    return delegate.children.length;
  }
  return -1;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('التحديث الصامت ما بيضيّعش الصفحة التانية المحمّلة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(
      chats: <ChatSummary>[for (var i = 1; i <= 120; i++) row(i)],
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // الصفحة التانية: نمرّر لآخر الصفحة الأولى عشان الفوتر يطلبها.
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -700));
      await tester.pump();
    }
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    expect(
      repo.calls.where((String c) => c.startsWith('loadChats:')).toList(),
      contains('loadChats:50'),
      reason: 'التمرير لازم يطلب الصفحة التانية، وإلا التست مش بيقيس الحالة',
    );

    final int loadedBefore = listRowCount(tester);
    expect(loadedBefore, greaterThan(50),
        reason: 'المفروض الصفحتين اتحمّلوا (١٠٠ صف) قبل التحديث');

    // السيرفر بيرجّع لقطة الإقلاع بس (سقفها `kBootSnapshotRowCap` = ١٠ صفوف)
    // — ده اللي بيحصل فعليًا في كل تحديث صامت.
    repo.bootSnapshotResult = BootSnapshot(
      chats: <ChatSummary>[for (var i = 1; i <= kBootSnapshotRowCap; i++) row(i)],
      flags: const <String, ChatFlags>{},
    );

    // نفس اللي بيعمله السحب للتحديث: `RefreshIndicator.onRefresh` بينادي
    // `_load(silent: true)`.
    final RefreshIndicator refresh =
        tester.widget<RefreshIndicator>(find.byType(RefreshIndicator).first);
    await refresh.onRefresh();
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));

    final int loadedAfter = listRowCount(tester);
    expect(loadedAfter, greaterThanOrEqualTo(loadedBefore),
        reason: 'التحديث رجّع القايمة من $loadedBefore صف لـ$loadedAfter — '
            'الصفحات المحمّلة بتضيع عند أي تحديث صامت');
  });
}
