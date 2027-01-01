import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/data/saved_chat.dart';

ChatSummary _chat({
  required String id,
  required ChatType type,
  required String title,
  required List<ChatMemberInfo> members,
}) =>
    ChatSummary(
      id: id,
      type: type,
      title: title,
      myRole: ChatRole.owner,
      seq: 0,
      members: members,
    );

const _me = ChatMemberInfo(
  userId: 'me',
  role: ChatRole.owner,
  username: 'abdullah',
  displayName: 'عبدالله',
);
const _friend = ChatMemberInfo(
  userId: 'friend',
  role: ChatRole.member,
  username: 'sara',
  displayName: 'سارة',
);

void main() {
  test('جروب بعضو واحد بعنوان المحفوظات = محفوظات', () {
    final chat = _chat(
      id: 'c1',
      type: ChatType.group,
      title: SavedChat.title,
      members: const [_me],
    );
    expect(SavedChat.isSaved(chat, 'me'), isTrue);
    expect(SavedChat.find(<ChatSummary>[chat], 'me')?.id, 'c1');
  });

  test('جروب فيه عضو تاني مش محفوظات', () {
    final chat = _chat(
      id: 'c2',
      type: ChatType.group,
      title: SavedChat.title,
      members: const [_me, _friend],
    );
    expect(SavedChat.isSaved(chat, 'me'), isFalse);
  });

  test('محادثة فردية بنفس العنوان مش محفوظات', () {
    final chat = _chat(
      id: 'c3',
      type: ChatType.direct,
      title: SavedChat.title,
      members: const [_me, _friend],
    );
    expect(SavedChat.isSaved(chat, 'me'), isFalse);
  });

  test('جروب بعضو واحد باسم تاني مش محفوظات', () {
    final chat = _chat(
      id: 'c4',
      type: ChatType.group,
      title: 'جروب فاضي',
      members: const [_me],
    );
    expect(SavedChat.isSaved(chat, 'me'), isFalse);
  });
}
