/// قراءة بيانات إشعار البوش.
///
/// السيرفر بيبعت كل القيم نصوص: `type`, `message_id`, `conversation_id`,
/// `sender_id`. النسخ القديمة كانت بتبعت `chat_id` و`seq`، والاتنين
/// مدعومين هنا عشان أي إصدار من السيرفر يشتغل من غير ما نكسر حاجة.
class PushPayload {
  const PushPayload({
    this.conversationId,
    this.messageId,
    this.senderId,
    this.seq,
    this.type,
    this.clientMsgId,
  });

  final String? conversationId;
  final String? messageId;
  final String? senderId;
  final int? seq;
  final String? type;

  /// مفتاح الرسالة اللي العميل ولّده وقت الإرسال. بيربط الإشعار بالرسالة
  /// اللي لسه في طابور الإرسال بتاعي (رسالتي أنا = مفيش إشعار).
  final String? clientMsgId;

  /// نوع تاني (تعديل/حذف/إشارة حضور) مش رسالة جديدة — ميعملش إشعار.
  bool get isNewMessage => type == null || type == 'new_message';

  /// مفتاح منع التكرار: الرسالة نفسها لو معانا message_id، وإلا محادثة+seq.
  /// المسار المحلي بيستخدم نفس المفاتيح دي، فالاتنين بيتصادموا على نفس
  /// الحجز ورسالة واحدة = إشعار واحد.
  List<String> get dedupeKeys {
    final keys = <String>[];
    final message = messageId;
    if (message != null && message.isNotEmpty) keys.add('msg:$message');
    final chat = conversationId;
    final sequence = seq;
    if (chat != null && chat.isNotEmpty && sequence != null) {
      keys.add('$chat:$sequence');
    }
    return keys;
  }

  static PushPayload fromData(Map<String, dynamic> data) {
    return PushPayload(
      conversationId:
          _text(data['conversation_id']) ?? _text(data['chat_id']),
      messageId: _text(data['message_id']),
      senderId: _text(data['sender_id']),
      seq: _int(data['seq']),
      type: _text(data['type']),
      clientMsgId: _text(data['client_msg_id']),
    );
  }

  static String? _text(Object? value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (value is num) return '$value';
    return null;
  }

  static int? _int(Object? value) {
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value.trim());
    return null;
  }
}

/// محادثة الإشعار اللي المفروض تتفتح.
///
/// السيرفر المفروض يبعت `conversation_id`، لكن لو نسخة قديمة أو مسار تاني
/// بعت `message_id` بس، لازم الدوس على الإشعار يفتح المحادثة برضه — فبنسأل
/// الداتابيز عن الرسالة نفسها (RLS بتتأكد إن المستخدم عضو في المحادثة).
Future<String?> resolveConversationId({
  String? conversationId,
  String? messageId,
  Future<String?> Function(String messageId)? lookupByMessage,
}) async {
  final direct = conversationId?.trim();
  if (direct != null && direct.isNotEmpty) return direct;
  final message = messageId?.trim();
  if (message == null || message.isEmpty) return null;
  if (lookupByMessage == null) return null;
  try {
    final found = await lookupByMessage(message);
    final trimmed = found?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  } catch (_) {
    return null;
  }
}
