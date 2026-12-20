import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/chat_summary.dart';

ChatMemberInfo member(String id, {String? avatar}) => ChatMemberInfo(
      userId: id,
      role: ChatRole.member,
      username: id,
      displayName: id,
      avatarUrl: avatar,
    );

void main() {
  test('members بتحفظ avatar_url من chat_list', () {
    final chat = ChatSummary.fromMap(<String, dynamic>{
      'id': 'c1',
      'type': 'direct',
      'title': '',
      'my_role': 'owner',
      'seq': 3,
      'members': <Map<String, dynamic>>[
        <String, dynamic>{
          'user_id': 'me',
          'role': 'owner',
          'username': 'abdullah',
          'display_name': 'عبدالله',
          'avatar_url': null,
        },
        <String, dynamic>{
          'user_id': 'friend',
          'role': 'member',
          'username': 'sara',
          'display_name': 'سارة',
          'avatar_url': 'avatars/sara.jpg',
        },
      ],
    });
    expect(chat.avatarUrlOf('friend'), 'avatars/sara.jpg');
    expect(chat.avatarUrlOf('me'), isNull);
  });

  test('صورة فاضية أو مسافات = مفيش صورة', () {
    final chat = ChatSummary(
      id: 'c1',
      type: ChatType.direct,
      title: '',
      myRole: ChatRole.owner,
      seq: 1,
      members: <ChatMemberInfo>[member('a', avatar: '  ')],
    );
    expect(chat.avatarUrlOf('a'), isNull);
    expect(chat.avatarUrlOf('unknown'), isNull);
  });
}
