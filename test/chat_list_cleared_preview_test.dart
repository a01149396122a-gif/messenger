// معاينة المحادثة الممسوحة: `chat_list` هو المصدر الوحيد للبريفيو.
//
// العيب اللي الاختبار ده بيحرسه: المستخدم مسح المحادثة (cleared_seq = آخر
// seq)، السيرفر بيرجّع صف `chat_list` معاينته فاضية و٠ رسايل — لكن الكاش
// المحلي على الجهاز لسه فيه النص القديم، والقايمة كانت بتعرضه.
//
// بيتشغل بـ: flutter test test/chat_list_cleared_preview_test.dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

const String _me = 'me';
const String _other = 'friend';

ChatSummary row({required String text, int seq = 11}) => ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: 'خالد',
      myRole: ChatRole.member,
      seq: seq,
      myLastReadSeq: seq,
      lastMessageText: text,
      lastMessageType: 'text',
      lastMessageAt: DateTime(2026, 12, 20, 4, 29),
      lastSenderId: _other,
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: _me,
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: _other,
            role: ChatRole.member,
            username: 'khaled',
            displayName: 'خالد'),
      ],
    );

Future<FakeRepository> pumpList(
  WidgetTester tester, {
  required ChatSummary serverRow,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final repo = FakeRepository(chats: <ChatSummary>[serverRow])
    ..bootSnapshotResult = BootSnapshot(
      chats: <ChatSummary>[serverRow],
      flags: <String, ChatFlags>{},
    );
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
  ));
  await tester.pump();
  return repo;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('محادثة ممسوحة: الكاش فيه نص قديم والسيرفر فاضي — الفاضي يكسب',
      (tester) async {
    // الكاش المحلي اللي على الجهاز من قبل المسح.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chat_list_cache_v1_$_me': jsonEncode(<Map<String, dynamic>>[
        row(text: 'الرسالة القديمة اللي اتمسحت').toMap(),
      ]),
    });

    final repo = await pumpList(tester, serverRow: row(text: ''));

    // فرصة للكاش إنه يرسم، وبعدها لرد `chat_list`.
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(repo.calls, contains('bootSnapshot'));
    expect(find.text('خالد'), findsOneWidget);
    expect(
      find.text('الرسالة القديمة اللي اتمسحت'),
      findsNothing,
      reason: 'صف `chat_list` معاينته فاضية — مفيش نص قديم يظهر من الكاش',
    );
    expect(find.text('ابدأ الكلام'), findsOneWidget);

    await tester.pump(const Duration(minutes: 2));
  });
}
