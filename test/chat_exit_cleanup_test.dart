import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:messenger/data/chat_exit_cleanup.dart';
import 'package:messenger/data/chat_list_cache.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/domain/models/message.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    LocalMessageStore.currentUser = 'me';
  });

  tearDown(() {
    LocalMessageStore.currentUser = null;
  });

  ChatMessage withMedia(String id, int seq, {String? thumb}) => ChatMessage(
        id: id,
        chatId: 'group-1',
        seq: seq,
        senderId: 'friend',
        content: '',
        type: 'image',
        createdAt: DateTime(2026, 12, 22, 10, seq),
        metadata: <String, dynamic>{
          'path': 'status/group-1/$id.jpg',
          if (thumb != null) 'thumb': thumb,
        },
      );

  test('الخروج بيمسح كاش الرسايل ووسائط المجموعة بس', () async {
    final store = LocalMessageStore();
    await store.save('group-1', <ChatMessage>[
      withMedia('m1', 1, thumb: 'thumbs/m1.jpg'),
      withMedia('m2', 2),
    ]);
    await store.save('group-2', <ChatMessage>[withMedia('m3', 3)]);

    final evicted = <String>[];
    final purged = await purgeLeftChat(
      chatId: 'group-1',
      uid: 'me',
      store: store,
      evictMedia: (path) async => evicted.add(path),
    );

    // ملفين للرسالة الأولى + ملف للتانية.
    expect(purged, 3);
    expect(evicted, contains('status/group-1/m1.jpg'));
    expect(evicted, contains('thumbs/m1.jpg'));
    expect(evicted, contains('status/group-1/m2.jpg'));

    // كاش المجموعة اللي خرجت منها اتشال، والتانية زي ما هي.
    expect(await store.load('group-1'), isEmpty);
    expect((await store.load('group-2')).length, 1);
  });

  test('المحادثة بتتشال من كاش القايمة والباقي بيفضل', () async {
    ChatSummary chat(String id, String title) => ChatSummary(
          id: id,
          type: ChatType.group,
          title: title,
          myRole: ChatRole.member,
          seq: 1,
          members: const <ChatMemberInfo>[],
          lastMessageText: '',
          lastMessageAt: DateTime(2026, 12, 22),
        );

    await ChatListCache.instance.save('me', <ChatSummary>[
      chat('group-1', 'الشلة'),
      chat('group-2', 'العيلة'),
    ]);

    await purgeLeftChat(
      chatId: 'group-1',
      uid: 'me',
      store: LocalMessageStore(),
      evictMedia: (_) async {},
    );

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('chat_list_cache_v1_me') ?? '';
    expect(raw.contains('group-1'), isFalse);
    expect(raw.contains('group-2'), isTrue);
  });
}
