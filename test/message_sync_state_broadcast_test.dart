import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_sync_state.dart';
import 'package:messenger/domain/models/message.dart';

/// البث بقى بيحمل صف الرسالة (patch_038). الاختبارات دي بتحمي القرار المهم:
/// رسالة من البث بتدخل المخزن بس لو الـ seq متصل باللي عندنا — أي فجوة
/// بترجّع false وبتخلّي اللي بينادي يعمل مزامنة عادية.
void main() {
  ChatMessage message({
    required int seq,
    int revision = 0,
    String content = 'نص',
    String? editedAt,
    String? deletedAt,
    Map<String, dynamic>? metadata,
  }) =>
      ChatMessage.fromMap(<String, dynamic>{
        'id': 'm$seq',
        'chat_id': 'c1',
        'seq': seq,
        'sender_id': 'u2',
        'content': content,
        'type': 'text',
        'created_at': '2026-12-20T20:00:00Z',
        'revision': revision,
        'edited_at': editedAt,
        'deleted_at': deletedAt,
        'metadata': metadata ?? <String, dynamic>{},
      });

  group('applyBroadcast', () {
    test('رسالة متصلة بالمؤشر بتدخل على طول', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[message(seq: 1, revision: 1)]);

      expect(state.applyBroadcast(message(seq: 2, revision: 2)), isTrue);
      expect(state.cursor, 2);
      expect(state.at(2)?.seq, 2);
    });

    test('رسالة بعد فجوة ما بتدخلش والمخزن ما بيتغيرش', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[message(seq: 1, revision: 1)]);

      expect(state.applyBroadcast(message(seq: 5, revision: 5)), isFalse);
      expect(state.cursor, 1);
      expect(state.at(5), isNull);
      expect(state.length, 1);
    });

    test('تعديل رسالة موجودة بيتطبق حتى لو seq أقدم من المؤشر', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[
        message(seq: 1, revision: 1),
        message(seq: 2, revision: 2),
      ]);
      expect(state.cursor, 2);

      final edited = message(
        seq: 1,
        revision: 3,
        content: 'بعد التعديل',
        editedAt: '2026-12-20T20:01:00Z',
      );
      expect(state.applyBroadcast(edited), isTrue);
      expect(state.at(1)?.content, 'بعد التعديل');
      expect(state.cursor, 2, reason: 'المؤشر ما بيرجعش لورا');
      expect(state.revCursor, 3);
    });

    test('حذف رسالة موجودة بيتطبق من البث', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[message(seq: 1, revision: 1)]);

      final deleted = message(
        seq: 1,
        revision: 2,
        deletedAt: '2026-12-20T20:02:00Z',
      );
      expect(state.applyBroadcast(deleted), isTrue);
      expect(state.at(1)?.isDeleted, isTrue);
    });

    test('نفس الرسالة مرتين ما بتعملش تكرار', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[message(seq: 1, revision: 1)]);

      expect(state.applyBroadcast(message(seq: 2, revision: 2)), isTrue);
      expect(state.applyBroadcast(message(seq: 2, revision: 2)), isTrue);
      expect(state.length, 2);
      expect(state.cursor, 2);
    });

    test('الفجوة بتتقفل: الناقص الأول وبعده الباقي', () {
      final state = MessageSyncState(capacity: 10);
      state.seedInitial(<ChatMessage>[message(seq: 1, revision: 1)]);

      expect(state.applyBroadcast(message(seq: 3, revision: 3)), isFalse);
      expect(state.applyBroadcast(message(seq: 2, revision: 2)), isTrue);
      // بعد ما 2 وصل، 3 اللي كان مرفوض لسه مش في المخزن، والمؤشر على 2.
      expect(state.cursor, 2);
      expect(state.applyBroadcast(message(seq: 3, revision: 3)), isTrue);
      expect(state.cursor, 3);
    });

    test('المؤشر بيبدأ من afterSeq (كاش) والرسالة اللي بعده بتتطبق', () {
      final state = MessageSyncState(afterSeq: 40, capacity: 10);
      expect(state.applyBroadcast(message(seq: 42, revision: 42)), isFalse);
      expect(state.applyBroadcast(message(seq: 41, revision: 41)), isTrue);
      expect(state.cursor, 41);
    });
  });

  group('شكل حمولة البث', () {
    test('صف الرسالة اللي جاي في msg بيتقرا بنفس مفاتيح REST', () {
      final parsed = ChatMessage.fromMap(<String, dynamic>{
        'id': 'a6f1f7c2-0000-4000-8000-000000000001',
        'chat_id': 'a6f1f7c2-0000-4000-8000-000000000002',
        'seq': 7,
        'sender_id': 'a6f1f7c2-0000-4000-8000-000000000003',
        'content': 'أهلاً',
        'type': 'image',
        'created_at': '2026-12-20T20:00:00Z',
        'edited_at': null,
        'deleted_at': null,
        'revision': 9,
        'reply_to': null,
        'metadata': <String, dynamic>{'path': 'chat/x.jpg', 'size': 1234},
        'client_msg_id': null,
      });

      expect(parsed.seq, 7);
      expect(parsed.content, 'أهلاً');
      expect(parsed.type, 'image');
      expect(parsed.isImage, isTrue);
      expect(parsed.revision, 9);
      expect(parsed.attachmentSize, 1234);
      expect(parsed.isDeleted, isFalse);
    });
  });
}
