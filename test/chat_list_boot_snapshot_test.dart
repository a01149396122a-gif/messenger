// الإقلاع في نداء واحد: القايمة والرايات من `boot_snapshot()` بدل نداءين،
// ومن غير ما الشاشة تخسر حاجة لو الدالة مش متاحة على القاعدة.
//
// بيتشغل بـ: flutter test test/chat_list_boot_snapshot_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/core/timeouts.dart';
import 'package:messenger/data/chat_list_cache.dart';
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

Future<FakeRepository> pumpList(
  WidgetTester tester, {
  BootSnapshot? snapshot,
  Object? snapshotError,
  bool resetPrefs = true,
}) async {
  if (resetPrefs) SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final repo = FakeRepository(
    chats: <ChatSummary>[for (var i = 1; i <= 3; i++) row(i)],
  )
    ..bootSnapshotResult = snapshot
    ..bootSnapshotError = snapshotError;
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
    // مفيش تحميل كامل تاني بعد اللقطة. الطلب الوحيد هو صفحة تكملة من آخر
    // اللقطة: اللقطة سقفها مش سقف الحساب، فمينفعش نحكم منها إن خلصنا.
    // (حساب فيه ٣ محادثات: الصفحة بترجع فاضية والترقيم بيقفل.)
    expect(repo.calls.where((c) => c.startsWith('loadChats')),
        <String>['loadChats:3'],
        reason: 'صفحة تكملة واحدة من آخر اللقطة، مش تحميل كامل');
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

  testWidgets('مهلة اللقطة والقايمة معروضة من الكاش: مفيش رحلة تانية',
      (tester) async {
    // القايمة اتحفظت من فتحة سابقة، فاللي على الشاشة مش فاضي.
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ChatListCache.instance.save('me', <ChatSummary>[row(1), row(2)]);

    final repo = await pumpList(
      tester,
      snapshotError: TimeoutException('مهلة', Timeouts.bootSnapshot),
      resetPrefs: false,
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(repo.calls, contains('bootSnapshot'));
    expect(
      repo.calls.where((c) => c.startsWith('loadChats')),
      isEmpty,
      reason: 'القايمة معروضة — مفيش داعي لرحلتين جداد على نفس الشبكة البطيئة',
    );
    expect(find.text('فريق 1'), findsOneWidget,
        reason: 'الكاش هو اللي على الشاشة');

    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('مهلة اللقطة من غير كاش: بيرجع للمسار القديم', (tester) async {
    final repo = await pumpList(
      tester,
      snapshotError: TimeoutException('مهلة', Timeouts.bootSnapshot),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(repo.calls, contains('bootSnapshot'));
    expect(
      repo.calls.where((c) => c.startsWith('loadChats')),
      isNotEmpty,
      reason: 'مفيش حاجة على الشاشة — لازم المسار القديم يشتغل',
    );
    expect(find.text('فريق 1'), findsOneWidget);

    await tester.pump(const Duration(minutes: 2));
  });
}
