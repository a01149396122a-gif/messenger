// الإقلاع في نداء واحد: القايمة والرايات من `boot_snapshot()` بدل نداءين،
// ومن غير ما الشاشة تخسر حاجة لو الدالة مش متاحة على القاعدة.
//
// بيتشغل بـ: flutter test test/chat_list_boot_snapshot_test.dart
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
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
    );

Future<FakeRepository> pumpList(WidgetTester tester, {BootSnapshot? snapshot}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final repo = FakeRepository(
    chats: <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)],
  )..bootSnapshotResult = snapshot;
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
  ));
  await tester.pump();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('boot_snapshot موجود: نداء واحد، والقايمة بتترسم', (tester) async {
    final repo = await pumpList(
      tester,
      snapshot: BootSnapshot(
        chats: <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)],
        flags: <String, ChatFlags>{},
      ),
    );

    expect(repo.calls, contains('bootSnapshot'));
    expect(repo.calls.where((c) => c.startsWith('loadChats')), isEmpty,
        reason: 'القايمة جت من الـsnapshot، مفيش نداء تاني');
    for (var i = 1; i <= 3; i++) {
      expect(find.text('فريق $i'), findsOneWidget);
    }
    // مؤقت فحص إذن الإشعارات (٩٠ ثانية) بيتفضّى قبل نهاية التست.
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('الدالة مش متاحة: الشاشة بترجع للمسار القديم', (tester) async {
    final repo = await pumpList(tester, snapshot: null);

    expect(repo.calls, contains('bootSnapshot'));
    expect(repo.calls.where((c) => c.startsWith('loadChats')), isNotEmpty,
        reason: 'لازم يرجع للنداء القديم لما الـsnapshot ما يوصلش');
    for (var i = 1; i <= 3; i++) {
      expect(find.text('فريق $i'), findsOneWidget);
    }
    // مؤقت فحص إذن الإشعارات (٩٠ ثانية) بيتفضّى قبل نهاية التست.
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('لقطة أقل من سقف السيرفر: مفيش فوتر ومفيش نداء صفحة زيادة',
      (tester) async {
    // ١٥ محادثة: أقل من `limit 40` في الـSQL، فمعناها «دي القايمة كلها».
    final repo = await pumpList(
      tester,
      snapshot: BootSnapshot(
        chats: <ChatSummary>[for (var i = 1; i <= 15; i++) row(i)],
        flags: <String, ChatFlags>{},
      ),
    );

    // نوصل لآخر القايمة: بناء الفوتر هو اللي بيشغّل طلب الصفحة الجاية.
    for (var i = 0; i < 4; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pump();
    }
    await tester.pump();

    expect(
      repo.calls.where((c) => c.startsWith('loadChats')),
      isEmpty,
      reason: 'اللقطة رجعت ١٥ من ٤٠، يبقى دي القايمة كلها — طلب صفحة '
          'زيادة بيرجع صفر صفوف وبيكلّف رحلة شبكة كاملة في الإقلاع',
    );
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('لقطة كاملة (٤٠): الفوتر بيظهر والترقيم بيشتغل', (tester) async {
    // الاتجاه التاني: لو اللقطة رجعت السقف كامل، ممكن يكون فيه صفحات —
    // الترقيم لازم يفضل شغال. من غير التست ده، «مفيش فوتر» ممكن تعدّي
    // لو الفوتر اتشال بالغلط خالص.
    final repo = await pumpList(
      tester,
      snapshot: BootSnapshot(
        chats: <ChatSummary>[for (var i = 1; i <= 40; i++) row(i)],
        flags: <String, ChatFlags>{},
      ),
    );

    for (var i = 0; i < 12; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -600));
      await tester.pump();
    }
    await tester.pump();

    expect(
      repo.calls.where((c) => c.startsWith('loadChats')),
      isNotEmpty,
      reason: 'اللقطة رجعت السقف كامل، الترقيم لازم يطلب الصفحة الجاية',
    );
    await tester.pump(const Duration(minutes: 2));
  });
}
