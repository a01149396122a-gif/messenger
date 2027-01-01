import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chat/group_info_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

ChatSummary _group() => const ChatSummary(
      id: 'g1',
      type: ChatType.group,
      title: 'مجموعة الاختبار',
      members: <ChatMemberInfo>[
        ChatMemberInfo(
          userId: 'me',
          role: ChatRole.owner,
          username: 'abdullah',
          displayName: 'عبدالله',
        ),
        ChatMemberInfo(
          userId: 'sara',
          role: ChatRole.member,
          username: 'sara',
          displayName: 'سارة',
        ),
        ChatMemberInfo(
          userId: 'omar',
          role: ChatRole.member,
          username: 'omar',
          displayName: 'عمر',
        ),
      ],
      myRole: ChatRole.owner,
      seq: 1,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('شيل عضو مرتين بسرعة = نداء واحد للسيرفر', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[_group()]);
    // النداء الأول بيتعلّق هنا لحد ما الاختبار يسيبه، فبنقدر ندوس تاني
    // واحنا لسه في نص العملية.
    final gate = Completer<void>();
    repo.removeGate = gate;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: GroupInfoScreen(
        repository: repo,
        chat: _group(),
        me: _me,
      ),
    ));
    await tester.pumpAndSettle();
    final rowMenu = find.descendant(
      of: find.byType(GroupMemberRow),
      matching: find.byIcon(Icons.more_vert),
    );

    // سارة: منيو ← شيله من المجموعة ← تأكيد.
    await tester.tap(rowMenu.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله'));
    await tester.pumpAndSettle();

    expect(
      repo.calls.where((c) => c.startsWith('removeMember')).length,
      1,
      reason: 'العملية الأولى لازم تكون ابتدت',
    );

    // واحنا لسه مستنيين: مفيش منيو تاني يتفتح على عضو تاني.
    expect(
      rowMenu,
      findsNothing,
      reason: 'منيو الأعضاء بيتقفل وانت في نص عملية',
    );

    gate.complete();
    await tester.pumpAndSettle();

    expect(
      repo.calls.where((c) => c.startsWith('removeMember')).length,
      1,
      reason: 'الضغطة التانية ما بعتتش نداء تاني',
    );
    // وبعد ما خلصت، المنوهات رجعت.
    // عمر بس اللي باقي بمنيو (انا مالك، مفيش منيو).
    expect(rowMenu, findsOneWidget);
    expect(find.text('سارة'), findsNothing);
  });

  // العيب اللي البوابة دي بتحميه: عملية السيرفر رفضها والشاشة بتقول «تم».
  // السيرفر بيرجع من غير خطأ لما مفيش صف اتغيّر، فالفحص بعد التنفيذ هو اللي
  // بيفرّق. هنا الـfake بيقلّد السيرفر: بيرجّع عادي وما بيشيلش العضو.
  testWidgets('السيرفر ما شالش العضو → «ما نفّذش» مش «تم»', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[_group()])
      ..memberChangesApply = false;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: GroupInfoScreen(
        repository: repo,
        chat: _group(),
        me: _me,
      ),
    ));
    await tester.pumpAndSettle();
    final rowMenu = find.descendant(
      of: find.byType(GroupMemberRow),
      matching: find.byIcon(Icons.more_vert),
    );

    await tester.tap(rowMenu.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله من المجموعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('شيله'));
    await tester.pumpAndSettle();

    expect(
      find.text('تم'),
      findsNothing,
      reason: 'العملية ما نفّذتش على السيرفر — «تم» هنا كدابة',
    );
    expect(find.text(memberActionNotAppliedMessage), findsOneWidget);
    // والعضو لسه في القايمة، لأن السيرفر ما شالش.
    expect(find.text('سارة'), findsOneWidget);
  });
}
