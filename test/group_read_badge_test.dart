// شارة «غير مقروء» في الجروب لازم تتصفّر بعد فتح المحادثة.
//
// العيب (بناء ٣١٦، بلاغ المستخدم): جروب عليه «١»، تفتحه وترجع → لسه «١»،
// وريلود → لسه «١». السبب: الشات كان بيبعت `mark_read` برقم محسوب من
// النسخة اللي عنده، والسيرفر بيحترمه ويسجّله زي ما هو — فآخر رسالة تفضل
// غير مقروءة. `mark_chat_read` بيقرا السقف من القاعدة نفسه.
//
// بيتشغل بـ: flutter test test/group_read_badge_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_repository.dart';
import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/data/permission_service.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

class _Granted implements PermissionGateway {
  const _Granted();
  @override
  Future<PermissionState> status(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<PermissionState> request(AppPermission permission) async =>
      PermissionState.granted;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> openNotificationSettings() async {}
  @override
  Future<bool> openAutostartSettings() async => false;
  @override
  Future<DeviceVendor> deviceVendor() async => DeviceVendor.unknown;
  @override
  Future<bool?> isIgnoringBatteryOptimizations() async => true;
  @override
  Future<bool> requestIgnoreBatteryOptimizations() async => true;
}

/// سيرفر بيحاكي السباق اللي اتقاس على ٣١٦: أول `mark_read` بيرجّع الرقم
/// اللي قبل آخر رسالة (49 والسقف 50)، والتاني بيرجّع السقف.
class _LaggingRepo extends FakeRepository {
  _LaggingRepo({
    required List<ChatSummary> chats,
    required Map<String, List<ChatMessage>> messages,
    required this.ceiling,
  }) : super(chats: chats, messages: messages);

  final int ceiling;
  int lastApplied = 0;
  int _calls = 0;

  @override
  Future<int> markRead({required String chatId, required int seq}) async {
    _calls++;
    // النداء الأول دايمًا متأخر واحد، وبعدها بنطبّق اللي اتبعت.
    final int applied = _calls == 1 ? ceiling - 1 : seq;
    if (applied > lastApplied) lastApplied = applied;
    return applied;
  }

  @override
  Future<ReceiptCeilings> fetchCeilings(String chatId) async =>
      ReceiptCeilings(delivered: ceiling, read: ceiling);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فتح جروب بيعلّم القراءة بسقف السيرفر مش برقم محسوب',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const ChatSummary chat = ChatSummary(
      id: 'chat-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.member,
      seq: 50,
      unreadCount: 1,
      myLastReadSeq: 49,
      members: <ChatMemberInfo>[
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
        ChatMemberInfo(
            userId: 'third',
            role: ChatRole.member,
            username: 'omar',
            displayName: 'عمر'),
      ],
    );
    final _LaggingRepo repo = _LaggingRepo(
      chats: const <ChatSummary>[chat],
      messages: <String, List<ChatMessage>>{
        'chat-1': <ChatMessage>[
          ChatMessage(
            id: 'm50',
            chatId: 'chat-1',
            seq: 50,
            senderId: 'friend',
            content: 'آخر رسالة',
            createdAt: DateTime(2026, 12, 27, 12),
          ),
        ],
      },
      ceiling: 50,
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext c, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: chat,
        permissionService: PermissionService(gateway: const _Granted()),
      ),
    ));
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(repo.lastApplied, 50,
        reason: 'القراءة ماوصلتش سقف المحادثة — الشارة هتفضل «١»');
  });

  testWidgets('فتح جروب قبل ما الصفحة الأولى توصل: برضه بيعلّم القراءة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const ChatSummary chat = ChatSummary(
      id: 'chat-1',
      type: ChatType.group,
      title: 'شلة الشغل',
      myRole: ChatRole.member,
      seq: 50,
      unreadCount: 1,
      myLastReadSeq: 49,
      members: <ChatMemberInfo>[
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
        ChatMemberInfo(
            userId: 'third',
            role: ChatRole.member,
            username: 'omar',
            displayName: 'عمر'),
      ],
    );
    // مفيش رسايل محمّلة — زي أول فتح على جروب كبير.
    final _LaggingRepo repo = _LaggingRepo(
      chats: const <ChatSummary>[chat],
      messages: const <String, List<ChatMessage>>{'chat-1': <ChatMessage>[]},
      ceiling: 50,
    );

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext c, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ChatScreen(
        repository: repo,
        me: repo.me,
        chat: chat,
        permissionService: PermissionService(gateway: const _Granted()),
      ),
    ));
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(repo.lastApplied, 50,
        reason: 'من غير رسايل محمّلة، الشات مابيسألش السيرفر خالص');
  });
}
