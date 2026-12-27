// برست رسايل والقايمة مفتوحة: الشارة لازم تزيد مع كل رسالة، مش تستنى
// قراءة الصف.
//
// العيب (بناء ٣٢٨): ٣ رسايل ورا بعض بفرق ~٢ ثانية → الشارة فضلت «١»،
// وبعد رسالتين كمان بقت «٥». العدّاد كان بيتأخر وبيتصحح لوحده.
//
// السبب: العدّاد بيتعرض من `unread_count` بتاع السيرفر
// (`seq - my_last_read_seq`)، والقراءة بترجع الصف قبل ما السيرفر يحدّثه.
// الحدث نفسه جاي بـ`seq` الرسالة، فبنحسب منه فورًا.
//
// flutter test test/chat_list_unread_burst_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row({int seq = 5, int readSeq = 5, int unread = 0}) => ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: 'سارة',
      myRole: ChatRole.member,
      seq: seq,
      myLastReadSeq: readSeq,
      unreadCount: unread,
      lastMessageText: 'قديمة',
      lastMessageAt: DateTime(2026, 12, 27, 19),
      members: const <ChatMemberInfo>[
        ChatMemberInfo(
            userId: 'me',
            role: ChatRole.member,
            username: 'abdullah',
            displayName: 'عبدالله'),
        ChatMemberInfo(
            userId: 'friend',
            role: ChatRole.member,
            username: 'sara',
            displayName: 'سارة'),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('٣ رسايل ورا بعض = شارة ٣ (مش ١)', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // السيرفر لسه بيرجّع الصف القديم (مقروء، seq=٥) — ده اللي كان بيخلي
    // الشارة تفضل «١» أو ترجع صفر.
    final repo = FakeRepository(chats: <ChatSummary>[row()]);
    final messages = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(messages.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        messageChanges: messages.stream,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    for (final int seq in <int>[6, 7, 8]) {
      messages.add(<String, dynamic>{
        'chat_id': 'c1',
        'seq': seq,
        'sender_id': 'friend',
        'event': 'INSERT',
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
    }
    // نستنى الديبونس وقراءة الصف.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('٣'), findsOneWidget,
        reason: 'الشارة مش «٣» — العدّاد بيتأخر ورا البرست');

    await tester.pump(const Duration(minutes: 2));
  });
}
