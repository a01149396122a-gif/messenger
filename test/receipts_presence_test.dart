import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:ui' show Locale;

import 'package:messenger/data/app_time.dart';
import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/data/presence_status.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/chat_colors.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

ChatMessage mine({required int seq, String content = 'رسالتي'}) => ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: 'me',
      content: content,
      createdAt: DateTime(2026, 12, 20, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppTime.debugLocale = const Locale('ar');
  });

  tearDown(() {
    AppTime.debugLocale = null;
  });

  group('حالة الطرف التاني', () {
    final now = DateTime(2026, 12, 20, 12, 0);

    test('نبضة حديثة = متصل الآن', () {
      final status = presenceStatusOf(now.subtract(const Duration(seconds: 25)), now: now);
      expect(status.online, isTrue);
      expect(status.label, 'متصل الآن');
    });

    test('ساعة الجهاز ورا السيرفر بلحظات ما تبقاش "آخر ظهور"', () {
      final status = presenceStatusOf(now.add(const Duration(seconds: 5)), now: now);
      expect(status.online, isTrue);
    });

    test('بعد النافذة بيبقى آخر ظهور بالساعة (مفيش نسبي)', () {
      final twoMin = now.subtract(const Duration(minutes: 2));
      expect(
        presenceStatusOf(twoMin, now: now).label,
        'آخر ظهور اليوم الساعة ${AppTime.clock(twoMin)}',
      );
      final hours = now.subtract(const Duration(hours: 3));
      expect(
        presenceStatusOf(hours, now: now).label,
        'آخر ظهور اليوم الساعة ${AppTime.clock(hours)}',
      );
      // مفيش أي صياغة نسبية في النص.
      expect(presenceStatusOf(twoMin, now: now).label.contains('قبل'), isFalse);
    });

    test('أمس والأقدم', () {
      final yesterday = now.subtract(const Duration(days: 1));
      expect(
        presenceStatusOf(yesterday, now: now).label,
        'آخر ظهور أمس الساعة ${AppTime.clock(yesterday)}',
      );
      final old = DateTime(2026, 11, 13, 9, 15);
      expect(
        presenceStatusOf(old, now: now).label,
        'آخر ظهور ${AppTime.fullDate(old)} الساعة ${AppTime.clock(old)}',
      );
    });

    test('مفيش معلومة = مفيش نص', () {
      final status = presenceStatusOf(null, now: now);
      expect(status.known, isFalse);
      expect(status.online, isFalse);
    });
  });

  testWidgets('فتح الشات فيه رسايل غير مقروءة بيسجل قراءة لآخر رسالة', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {
        'chat-1': [
          message(id: 'm1', chatId: 'chat-1', seq: 1),
          message(id: 'm2', chatId: 'chat-1', seq: 2),
          message(id: 'm3', chatId: 'chat-1', seq: 3),
        ],
      },
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    // علامة القراءة بتتبعت بعد تجميع 600 مللي.
    await tester.pump(const Duration(milliseconds: 700));

    expect(repo.calls.any((c) => c == 'markRead:3'), isTrue);
  });

  testWidgets('الرسايل المخزّنة بتتسجل مقروءة عند الفتح من غير أي رسالة جديدة', (tester) async {
    final cached = <ChatMessage>[
      message(id: 'm1', chatId: 'chat-1', seq: 1),
      message(id: 'm2', chatId: 'chat-1', seq: 2),
    ];
    SharedPreferences.setMockInitialValues(<String, Object>{
      'msgs_v2_anon_chat-1':
          jsonEncode(cached.map((m) => m.toLocalJson()).toList()),
    });
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    )..emitOnWatch = false;

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 700));

    // مفيش أي حدث جاي من القناة — القراءة جاية من اللي ظاهر على الشاشة.
    expect(repo.calls.where((c) => c.startsWith('markRead')).toList(), contains('markRead:2'));
  });

  testWidgets('رسالتي: ✓✓ رمادي = وصل، و✓✓ سماوي = اتقرأ', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': [mine(seq: 1)]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    var icon = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
    expect(icon.color, AppChatColors.dark.statusDelivered);

    // الطرف التاني قرأ الرسالة
    repo.readCeiling = 1;
    await tester.pump(const Duration(seconds: 61)); // دورة السؤال الدوري
    await tester.pumpAndSettle();

    icon = tester.widget<Icon>(find.byIcon(Icons.done_all_rounded));
    expect(icon.color, AppChatColors.dark.statusRead);
  });

  testWidgets('عنوان المحادثة الفردية بيقول متصل الآن', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    repo.lastSeen['friend'] = DateTime.now().subtract(const Duration(seconds: 20));

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('lastSeenOf:friend'));
    expect(find.text('متصل الآن'), findsOneWidget);
  });

  testWidgets('آخر ظهور قديم بيظهر بالنص، والبروفايل بيفتح من الاسم', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    final seen = DateTime.now().subtract(const Duration(minutes: 5));
    repo.lastSeen['friend'] = seen;
    // الوقت الحقيقي بالساعة، مش «قبل 5 دقايق».
    final label = 'آخر ظهور اليوم الساعة ${AppTime.clock(seen)}';

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    expect(find.text(label), findsOneWidget);

    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();

    expect(find.text('@sara'), findsOneWidget);
    expect(find.text(label), findsNWidgets(2));
  });

  testWidgets('إشارة «بيكتب» بتوصل من قناة المحادثة نفسها', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    // نفس القناة اللي الرسايل جاية عليها: مفيش اشتراك تاني للكتابة.
    repo.typingController.add(<String, dynamic>{'user_id': 'friend'});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('سارة بيكتب...'), findsOneWidget);
  });

  testWidgets('القناة السليمة: فحص الصحة مش بيعمل أي نداء', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('ensureChatChannel')), isFalse);
    expect(repo.calls, isNot(contains('loadNewer')));
  });

  testWidgets('القناة واقعة: فحص الصحة بيعيد الاشتراك', (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    repo.channelSubscribed = false;
    repo.realtimeConnected = false;

    await tester.pumpWidget(chatApp(repo, directChat()));
    await tester.pumpAndSettle();
    expect(repo.calls.any((c) => c.startsWith('ensureChatChannel')), isFalse);

    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('ensureChatChannel:chat-1'));
    expect(repo.channelSubscribed, isTrue);
  });

  testWidgets('المجموعة مش بتسأل عن آخر ظهور', (tester) async {
    final repo = FakeRepository(chats: [groupChat()], messages: {'group-1': <ChatMessage>[]});
    await tester.pumpWidget(chatApp(repo, groupChat()));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('lastSeenOf')), isFalse);
    expect(find.text('2 أعضاء'), findsOneWidget);
  });
}
