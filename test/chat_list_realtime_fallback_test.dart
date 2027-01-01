// رسالة واصلة والقناة اللحظية ميتة: الصف لازم يظهر من غير ما المستخدم يعمل
// ريفريش.
//
// العيب (بناء ٣٢١): رسالة وصلت والقايمة مفتوحة، والصف ظهر بعد ~٤٩ ثانية.
// القايمة بتعتمد على قناة `user:<uid>`؛ لو السوكت مات من غير ما المكتبة
// تعرف، مفيش أي حدث بيوصل ومفيش أي حاجة بتسأل السيرفر تاني.
//
// بيتشغل بـ: flutter test test/chat_list_realtime_fallback_test.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatSummary row(String id, String title, {int seq = 1}) => ChatSummary(
      id: id,
      type: ChatType.direct,
      title: title,
      myRole: ChatRole.member,
      seq: seq,
      lastMessageText: 'آخر رسالة',
      lastMessageAt: DateTime(2026, 12, 27, 12),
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

  testWidgets('القناة مش متصلة: القايمة بتسأل السيرفر كل ٢٠ ثانية',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final repo = FakeRepository(chats: <ChatSummary>[row('c1', 'خالد')]);
    final messages = StreamController<Map<String, dynamic>>.broadcast();
    addTearDown(messages.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        messageChanges: messages.stream,
        // شبكة الأمان هي موضوع التست، فبنفعّلها صراحة (الافتراضي بيقفلها
        // لما مصدر الأحداث بييجي من برّه).
        enableRealtimeFallback: true,
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final int before =
        repo.calls.where((String c) => c.startsWith('loadChats')).length;
    // القناة مش متصلة في التست (مفيش سوبابيز)، فالدورة لازم تشتغل.
    await tester.pump(const Duration(seconds: 21));
    await tester.pump(const Duration(milliseconds: 50));
    final int after =
        repo.calls.where((String c) => c.startsWith('loadChats')).length;
    expect(after, greaterThan(before),
        reason: 'مفيش أي سؤال للسيرفر — الرسالة هتفضل مش ظاهرة');

    // التست مش محتاج تيمرات مفتوحة في الآخر.
    await tester.pump(const Duration(minutes: 2));
  });
}
