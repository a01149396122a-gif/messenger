import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// قياس إعادة تحميل قايمة المحادثات بعد الرجوع من شات.
///
/// السؤال: فتح شات واحد ورجوع — كام صف محادثة اتبنى من الأول، وكام
/// قراءة شبكة حصلت؟
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<ChatMessage> messagesFor(String chatId, int count) => <ChatMessage>[
        for (int i = 1; i <= count; i++)
          ChatMessage(
            id: '$chatId-m$i',
            chatId: chatId,
            seq: i,
            senderId: i.isEven ? 'me' : 'friend',
            content: 'رسالة $i',
            createdAt: DateTime(2026, 12, 20, 10, 0).add(Duration(minutes: i)),
          ),
      ];

  Map<String, int> networkCalls(FakeRepository repo) {
    int count(String prefix) =>
        repo.calls.where((c) => c.startsWith(prefix)).length;
    return <String, int>{
      'loadChats': count('loadChats'),
      'flags': count('loadChatFlags'),
      'loadChat': count('loadChat:'),
    };
  }

  void report(String label, int rows, FakeRepository repo) {
    final net = networkCalls(repo);
    debugPrint(
      'MEASURE $label ${jsonEncode(<String, Object>{
        'rows_rebuilt': rows,
        'network': net,
        'network_total': net.values.fold<int>(0, (a, b) => a + b),
      })}',
    );
  }

  Future<FakeRepository> pumpList(
    WidgetTester tester,
    List<ChatSummary> chats,
  ) async {
    final repo = FakeRepository(
      chats: chats,
      messages: <String, List<ChatMessage>>{
        'group-1': messagesFor('group-1', 30),
        'chat-1': messagesFor('chat-1', 20),
      },
    );
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ChatListScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    return repo;
  }

  testWidgets('فتح شات ورجوع — مفيش جديد', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final chats = <ChatSummary>[groupChat(), directChat(), savedChatSummary()];
    final repo = await pumpList(tester, chats);

    ChatListScreen.debugRowBuilds = 0;
    repo.calls.clear();

    await tester.tap(find.text('الشلة'));
    await tester.pumpAndSettle();
    report('after_open', ChatListScreen.debugRowBuilds, repo);

    ChatListScreen.debugRowBuilds = 0;
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    report('after_pop_unchanged', ChatListScreen.debugRowBuilds, repo);
  });

  testWidgets('فتح شات ورجوع — وصلت رسالة وهو جوه', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final chats = <ChatSummary>[groupChat(), directChat(), savedChatSummary()];
    final repo = await pumpList(tester, chats);

    await tester.tap(find.text('الشلة'));
    await tester.pumpAndSettle();

    // «رسالة وصلت» أثناء وجوده في الشات: seq أعلى وعدد غير مقروء.
    final before = chats[0];
    chats[0] = ChatSummary(
      id: before.id,
      type: before.type,
      title: before.title,
      myRole: before.myRole,
      seq: before.seq + 1,
      members: before.members,
      lastMessageText: 'رسالة جديدة',
      lastMessageAt: DateTime(2026, 12, 20, 11, 0),
      unreadCount: 1,
    );

    ChatListScreen.debugRowBuilds = 0;
    repo.calls.clear();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    report('after_pop_changed', ChatListScreen.debugRowBuilds, repo);

    // الصف المعروض لازم يكون الجديد: الرسالة والعدد اتحدّثوا.
    expect(find.textContaining('رسالة جديدة'), findsWidgets);
  });
}
