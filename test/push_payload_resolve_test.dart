import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/push_payload.dart';

void main() {
  test('لو conversation_id موجود مش بنسأل على حاجة', () async {
    var lookups = 0;
    final id = await resolveConversationId(
      conversationId: 'c-1',
      messageId: 'm-1',
      lookupByMessage: (messageId) async {
        lookups++;
        return 'c-wrong';
      },
    );
    expect(id, 'c-1');
    expect(lookups, 0);
  });

  test('من غير conversation_id بنجيب المحادثة من message_id', () async {
    String? asked;
    final id = await resolveConversationId(
      conversationId: null,
      messageId: 'm-9',
      lookupByMessage: (messageId) async {
        asked = messageId;
        return 'c-9';
      },
    );
    expect(asked, 'm-9');
    expect(id, 'c-9');
  });

  test('من غير الاتنين مفيش فتح', () async {
    expect(await resolveConversationId(), isNull);
  });

  test('لو البحث فشل أو رجع فاضي، بنرجع null من غير كسر', () async {
    expect(
      await resolveConversationId(
        messageId: 'm-2',
        lookupByMessage: (messageId) async => null,
      ),
      isNull,
    );
    expect(
      await resolveConversationId(
        messageId: 'm-3',
        lookupByMessage: (messageId) async => throw StateError('no net'),
      ),
      isNull,
    );
    expect(
      await resolveConversationId(
        conversationId: '   ',
        messageId: 'm-4',
        lookupByMessage: (messageId) async => '  ',
      ),
      isNull,
    );
  });
}
