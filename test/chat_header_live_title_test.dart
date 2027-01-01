// هيدر المحادثة لازم يتحدّث لما اسم المجموعة يتغيّر من حساب تاني.
//
// الاسم مش في `ChatMeta` (اللي فيه الإعدادات وعدد الأعضاء)، فمسار
// `_refreshChatRow` مابيحدّثهوش. اللي بيحدّثه هو قراءة صف المحادثة كامل
// (`_refreshLiveChat`) بعد إشارة التغيير — والتغيير بيوصل كرسالة نظام.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

ChatMessage _system(int seq, String text) => ChatMessage(
      id: 'sys-$seq',
      chatId: 'group-1',
      seq: seq,
      senderId: 'friend',
      content: text,
      type: 'system',
      createdAt: DateTime.now(),
    );

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 14; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('اسم المجموعة بيتحدّث في الهيدر من غير ما الشات يتقفل',
      (WidgetTester tester) async {
    final List<ChatSummary> chats = <ChatSummary>[groupChat()];
    final FakeRepository repo = FakeRepository(
      chats: chats,
      messages: <String, List<ChatMessage>>{'group-1': <ChatMessage>[]},
    );
    final StreamController<List<ChatMessage>> live =
        StreamController<List<ChatMessage>>.broadcast();
    repo.watchController = live;
    addTearDown(live.close);

    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(repository: repo, me: repo.me, chat: chats.first),
    ));
    await _settle(tester);
    expect(find.text('الشلة'), findsWidgets, reason: 'الاسم القديم لازم يبان');

    // حد تاني غيّر الاسم: الصف على السيرفر بقى غير، والتريجر بيبعت رسالة نظام.
    chats[0] = chats[0].copyWith(title: 'الشلة الجديدة');
    live.add(<ChatMessage>[
      _system(3, 'غيّر اسم المجموعة لـ «الشلة الجديدة»'),
    ]);
    await _settle(tester);

    expect(find.text('الشلة الجديدة'), findsWidgets,
        reason: 'الهيدر لازم يقرا الصف الجديد بعد رسالة النظام');
    expect(find.text('الشلة'), findsNothing,
        reason: 'الاسم القديم فضل في الهيدر');
  });
}
