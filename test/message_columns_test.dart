import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_columns.dart';
import 'package:messenger/domain/models/message.dart';

/// القايمة المحددة لأعمدة `messages` لازم تغطي كل مفتاح بيقراه
/// `ChatMessage.fromMap`. العمود الناقص ما بيرمي خطأ — بيقع null بصمت،
/// والرسالة تبان من غير محتوى أو وقت. الاختبارات دي بتحرس التطابق ده.
Map<String, dynamic> _fullRow() => <String, dynamic>{
      'id': 'm1',
      'chat_id': 'c1',
      'seq': 7,
      'sender_id': 'u2',
      'content': 'نص الرسالة',
      'type': 'image',
      'created_at': '2026-12-20T10:00:00Z',
      'edited_at': '2026-12-20T11:00:00Z',
      'deleted_at': '2026-12-20T12:00:00Z',
      'expires_at': '2026-12-21T10:00:00Z',
      'revision': 42,
      'reply_to': 'm0',
      'client_msg_id': 'cid-1',
      'metadata': <String, dynamic>{'path': 'a/b.jpg'},
    };

/// بصمة كل الحقول اللي fromMap بيقراها — بتتغيّر لو أي حقل اتغيّر.
String _fingerprint(ChatMessage m) => <Object?>[
      m.id,
      m.chatId,
      m.seq,
      m.senderId,
      m.content,
      m.type,
      m.createdAt.toUtc().toIso8601String(),
      m.editedAt?.toUtc().toIso8601String(),
      m.deletedAt?.toUtc().toIso8601String(),
      m.expiresAt?.toUtc().toIso8601String(),
      m.revision,
      m.replyTo,
      m.clientMsgId,
      m.metadata.toString(),
    ].join('|');

Set<String> _columns(String list) =>
    list.split(',').map((c) => c.trim()).where((c) => c.isNotEmpty).toSet();

void main() {
  test('قايمة الأعمدة = كل المفاتيح اللي fromMap بيقراها', () {
    expect(_columns(kMessageColumns), _fullRow().keys.toSet());
  });

  test('كل عمود في القايمة بيأثر فعلًا على fromMap', () {
    final full = _fingerprint(ChatMessage.fromMap(_fullRow()));
    for (final key in _columns(kMessageColumns)) {
      final without = Map<String, dynamic>.from(_fullRow())..remove(key);
      // id وchat_id إجباريين: غيابهم بيرمي TypeError مش بيقع null.
      if (key == 'id' || key == 'chat_id') {
        expect(
          () => ChatMessage.fromMap(without),
          throwsA(isA<TypeError>()),
          reason: 'العمود $key إجباري في fromMap',
        );
        continue;
      }
      expect(
        _fingerprint(ChatMessage.fromMap(without)),
        isNot(full),
        reason: 'العمود $key مش بيقراه fromMap — شيله من القايمة',
      );
    }
  });

  test('أعمدة السيرفر المولّدة مش بتشمل اللي إحنا بعتاه', () {
    final generated = _columns(kGeneratedMessageColumns);
    expect(generated.difference(_columns(kMessageColumns)), isEmpty);
    // الحقول دي إحنا شايلينها في الـpayload، فطلبها تاني كتابة على الفاضي.
    for (final sent in <String>[
      'content',
      'metadata',
      'type',
      'client_msg_id',
      'reply_to',
      'chat_id',
      'sender_id',
    ]) {
      expect(generated, isNot(contains(sent)), reason: '$sent جاي من الـpayload');
    }
  });

  test('دمج الـpayload مع الأعمدة المولّدة بيرجّع رسالة كاملة', () {
    final payload = <String, dynamic>{
      'chat_id': 'c1',
      'sender_id': 'u2',
      'content': 'أهو',
      'type': 'text',
      'client_msg_id': 'cid-2',
      'metadata': <String, dynamic>{'k': 'v'},
    };
    final generatedRow = <String, dynamic>{
      'id': 'm9',
      'seq': 12,
      'revision': 50,
      'created_at': '2026-12-20T10:00:00Z',
      'edited_at': null,
      'deleted_at': null,
      'expires_at': null,
    };

    final m = ChatMessage.fromMap(<String, dynamic>{...payload, ...generatedRow});

    expect(m.id, 'm9');
    expect(m.seq, 12);
    expect(m.revision, 50);
    expect(m.content, 'أهو');
    expect(m.type, 'text');
    expect(m.clientMsgId, 'cid-2');
    expect(m.metadata, <String, dynamic>{'k': 'v'});
    expect(m.createdAt, isNotNull);
  });
}
