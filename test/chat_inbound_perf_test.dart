// قياس زمن وصول الرسالة الواردة: `PerfLog.record('inbound', …)`.
//
// ليه الاختبار ده: القياس الغلط أسوأ من مفيش قياس. لو سجلنا صفحة التاريخ
// اللي بتتحمّل عند فتح الشات، الرقم يطلع بالساعات ويخرّب المتوسط؛ ولو
// سجلنا رسايل الطرف التاني بس (مش رسايلي أنا، اللي ليها `send_ack`).
//
// بيتشغل بـ: flutter test test/chat_inbound_perf_test.dart
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/perf_log.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// قياسات `inbound` المسجلة لحد دلوقتي.
Future<List<int>> _inbound() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('perf_v1');
  if (raw == null || raw.isEmpty) return <int>[];
  final list = jsonDecode(raw) as List<dynamic>;
  return <int>[
    for (final item in list)
      if (item is Map && item['name'] == 'inbound') (item['ms'] as num).toInt(),
  ];
}

ChatMessage _msg(
  int seq, {
  String senderId = 'friend',
  required DateTime createdAt,
}) =>
    ChatMessage(
      id: 'm$seq',
      chatId: 'chat-1',
      seq: seq,
      senderId: senderId,
      content: 'رسالة $seq',
      createdAt: createdAt,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('صفحة التاريخ عند الفتح ما بتتسجلش، والوصول اللحظي بيتسجل',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    final live = StreamController<List<ChatMessage>>.broadcast();
    repo.watchController = live;
    addTearDown(live.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    // ١) الدفعة الأولى في شات من غير كاش = تاريخ المحادثة (قديم).
    final now = DateTime.now();
    live.add(<ChatMessage>[
      _msg(1, createdAt: now.subtract(const Duration(days: 3))),
      _msg(2, createdAt: now.subtract(const Duration(days: 2))),
      _msg(3, createdAt: now.subtract(const Duration(days: 1))),
    ]);
    await tester.pumpAndSettle();
    expect(await _inbound(), isEmpty,
        reason: 'تحميل التاريخ مش زمن وصول — قياسه بيطلع بالأيام');

    // ٢) رسالة واردة لحظية عمرها ٥ ثواني: تتسجل مرة واحدة بقيمة قريبة.
    live.add(<ChatMessage>[
      _msg(4, createdAt: DateTime.now().subtract(const Duration(seconds: 5))),
    ]);
    await tester.pumpAndSettle();
    var measured = await _inbound();
    expect(measured, hasLength(1));
    expect(measured.single, greaterThan(4000));
    expect(measured.single, lessThan(30000));

    // ٣) رسالتي أنا (الإرسال ليه `send_ack`): ما تتسجلش.
    live.add(<ChatMessage>[
      _msg(5,
          senderId: 'me',
          createdAt: DateTime.now().subtract(const Duration(seconds: 5))),
    ]);
    await tester.pumpAndSettle();
    expect(await _inbound(), hasLength(1),
        reason: 'رسايلي أنا مش «واردة»');

    // ٤) دفعة فيها قديم وجديد: قياس واحد، وبالأحدث مش بأقدمهم.
    live.add(<ChatMessage>[
      _msg(6, createdAt: DateTime.now().subtract(const Duration(minutes: 2))),
      _msg(7, createdAt: DateTime.now().subtract(const Duration(seconds: 2))),
    ]);
    await tester.pumpAndSettle();
    measured = await _inbound();
    expect(measured, hasLength(2), reason: 'قياس واحد لكل دفعة، مش لكل رسالة');
    expect(measured.last, lessThan(20000),
        reason: 'الأحدث (٢ ثانية) هو اللي المستخدم حاسس بيه، مش الأقدم (دقيقتين)');
  });

  testWidgets('الدفعة اللي فيها تحديث لرسالة قديمة ما بتتسجلش',
      (tester) async {
    final repo = FakeRepository(
      chats: [directChat()],
      messages: {'chat-1': <ChatMessage>[]},
    );
    final live = StreamController<List<ChatMessage>>.broadcast();
    repo.watchController = live;
    addTearDown(live.close);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: ChatScreen(repository: repo, me: repo.me, chat: directChat()),
    ));
    await tester.pumpAndSettle();

    final now = DateTime.now();
    live.add(<ChatMessage>[_msg(1, createdAt: now)]);
    await tester.pumpAndSettle();
    live.add(<ChatMessage>[_msg(2, createdAt: now)]);
    await tester.pumpAndSettle();
    final before = (await _inbound()).length;

    // نفس الرسالة (نفس seq) بتوصل تاني بعد تعديل — مش وصول جديد.
    live.add(<ChatMessage>[_msg(2, createdAt: now)]);
    await tester.pumpAndSettle();
    expect((await _inbound()).length, before,
        reason: 'تحديث رسالة شفناها مش رسالة واردة جديدة');
  });
}
