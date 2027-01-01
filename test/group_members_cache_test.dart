// test-quality: upsert/قراءة كاش المحادثات والأدوار — تخزين محلي، مفيش واجهة.
// بعد أي تغيير دور/مالك، كاش القايمة لازم يتحدّث — وإلا أول فتح لمعلومات
// المجموعة بيعرض النسخة القديمة (مالك قديم) جنب نسخة السيرفر (مالك جديد).
//
// ملاحظة: النداء الفعلي من شاشة معلومات المجموعة مغطّى بفحص على المصدر
// (مفيش تست widget بيفتح منيو العضو — لسه مفيش harness ليه).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/chat_list_cache.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:shared_preferences/shared_preferences.dart';

const ChatMemberInfo _me = ChatMemberInfo(
    userId: 'me', role: ChatRole.owner, username: 'abdullah', displayName: 'عبدالله');
const ChatMemberInfo _sara = ChatMemberInfo(
    userId: 'u-sara', role: ChatRole.member, username: 'sara', displayName: 'سارة');

ChatSummary _chat({ChatRole saraRole = ChatRole.member}) => ChatSummary(
      id: 'c1',
      type: ChatType.group,
      title: 'شلة',
      members: <ChatMemberInfo>[
        _me,
        ChatMemberInfo(
            userId: 'u-sara',
            role: saraRole,
            username: 'sara',
            displayName: 'سارة'),
      ],
      myRole: ChatRole.owner,
      seq: 5,
      lastMessageText: 'تمام',
      lastMessageAt: DateTime(2026, 12, 22, 10, 30),
    );

String _source(String path) => File(path)
    .readAsStringSync()
    .split('\n')
    .map((String line) => line.replaceAll(RegExp(r'//.*$'), ''))
    .join('\n');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('upsert بيستبدل المحادثة في الكاش بدورها الجديد', () async {
    await ChatListCache.instance.save('me', <ChatSummary>[_chat()]);
    await ChatListCache.instance
        .upsert('me', _chat(saraRole: ChatRole.admin));

    final List<ChatSummary> cached = await ChatListCache.instance.load('me');
    expect(cached, hasLength(1));
    final ChatMemberInfo sara = cached.single.members
        .firstWhere((ChatMemberInfo m) => m.userId == 'u-sara');
    expect(sara.role, ChatRole.admin,
        reason: 'الكاش فضل بالدور القديم بعد upsert');
  });

  test('upsert بيضيف محادثة مش موجودة بدل ما يرمي', () async {
    await ChatListCache.instance.upsert('me', _chat());
    final List<ChatSummary> cached = await ChatListCache.instance.load('me');
    expect(cached.map((ChatSummary c) => c.id), <String>['c1']);
  });

  test('شاشة معلومات المجموعة بتحدّث الكاش في مساري التغيير', () {
    final String src = _source('lib/features/chat/group_info_screen.dart');
    // مسار تغيير الدور/الإزالة + مسار تسليم الملكية.
    expect('unawaited(_cacheMembers())'.allMatches(src).length, 2,
        reason: 'مش كل مسارات تغيير الدور/المالك بتحدّث الكاش');
    expect(src.contains('ChatListCache.instance'), isTrue);
  });
}
