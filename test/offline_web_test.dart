@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web/web.dart' as web;

import 'package:messenger/data/models/chat_summary.dart';
import 'package:messenger/data/models/message.dart';
import 'package:messenger/data/network_status.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

/// اختبارات المتصفح الحقيقي (flutter test --platform chrome):
/// التخزين هنا localStorage فعليًا، وأحداث الشبكة أحداث المتصفح نفسها.
Widget chatApp(FakeRepository repo, ChatSummary chat) => MaterialApp(
      theme: AppTheme.dark(),
      home: ChatScreen(repository: repo, me: repo.me, chat: chat),
    );

Future<void> pumpFrames(WidgetTester tester, [int frames = 30]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

void fireNetworkEvent(String type) {
  web.window.dispatchEvent(web.Event(type));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    web.window.localStorage.clear();
    NetworkStatus.instance.debugSetOnline(true);
  });

  test('أحداث المتصفح online/offline بتوصل للـNetworkStatus', () async {
    NetworkStatus.instance.start();
    fireNetworkEvent('offline');
    await Future<void>.delayed(Duration.zero);
    expect(NetworkStatus.instance.isOnline, isFalse);
    fireNetworkEvent('online');
    await Future<void>.delayed(Duration.zero);
    expect(NetworkStatus.instance.isOnline, isTrue);
  });

  test('الطابور بيتكتب في localStorage فعليًا وبيرجع بعد ما الذاكرة تتصفّر',
      () async {
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_v1_web'));
    await Outbox.instance.enqueue(OutboxItem(
      clientMsgId: 'web-1',
      chatId: 'chat-1',
      text: 'رسالة من المتصفح',
      createdAt: DateTime.parse('2026-12-21T00:00:00Z'),
    ));

    final raw = web.window.localStorage.getItem('flutter.outbox_v1_web');
    expect(raw, isNotNull);
    expect(raw!, contains('رسالة من المتصفح'));

    // "إعادة تحميل": الذاكرة بتتصفّر والتخزين بيفضل.
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_v1_web'));
    final restored = await Outbox.instance.all();
    expect(restored.length, 1);
    expect(restored.first.text, 'رسالة من المتصفح');
  });

  testWidgets('المتصفح offline: الرسالة بتتحفظ والبانر بيظهر، وأول ما يرجع '
      'بتتبعت لوحدها', (tester) async {
    Outbox.instance.useStoreForTest(OutboxPrefsStore('outbox_v1_web'));
    final repo = FakeRepository(
      chats: <ChatSummary>[directChat()],
      messages: <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
    );

    await tester.pumpWidget(chatApp(repo, directChat()));
    await pumpFrames(tester);

    NetworkStatus.instance.start();
    fireNetworkEvent('offline');
    await pumpFrames(tester, 5);

    await tester.enterText(find.byType(TextField).first, 'رسالة من غير نت');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byIcon(Icons.send_rounded), warnIfMissed: false);
    await pumpFrames(tester);

    // في الطابور على الجهاز، ومفيش محاولة شبكة أصلًا.
    expect(await Outbox.instance.count, 1);
    expect(repo.calls.where((c) => c.startsWith('sendMessage:')), isEmpty);
    expect(find.textContaining('مستنية'), findsWidgets);

    // النت رجع — حدث المتصفح الحقيقي.
    fireNetworkEvent('online');
    await pumpFrames(tester, 40);

    expect(repo.calls.where((c) => c == 'sendMessage:رسالة من غير نت').length, 1);
    expect(await Outbox.instance.count, 0);
  });
}
