import './message.dart';

/// المفتاح اللي اللمحة بتتحفظ تحته جوه metadata الرسالة.
const String replySnapshotKey = 'reply_snapshot';

/// لمحة قصيرة من الرسالة الأصلية، بتتحفظ مع الرد نفسه.
///
/// الفقاعة بتحاول تلاقي الأصل في الرسايل المحمّلة الأول. لو مش موجود —
/// رد على رسالة قديمة خرجت من النافذة المحمّلة، أو الرسالة اتشالت — بتعرض
/// اللمحة دي بدل ما تقول "رسالة مش موجودة" وهي في الحقيقة موجودة.
class ReplySnapshot {
  const ReplySnapshot({
    required this.messageId,
    required this.senderId,
    required this.senderName,
    required this.preview,
  });

  /// أقصى طول للنص اللي بيتحفظ. اللمحة للعرض مش للأرشفة.
  static const int maxPreview = 160;

  final String messageId;

  /// فاضي لو الحساب اتحذف.
  final String senderId;

  /// اسم المرسل وقت الرد (بيفضل زي ما كان حتى لو غيّر اسمه بعدين).
  final String senderName;

  /// أول سطرين من الأصل — بيفضل فيه سطر جديد زي ما هو.
  final String preview;

  factory ReplySnapshot.of(ChatMessage original, String senderName) =>
      ReplySnapshot(
        messageId: original.id,
        senderId: original.senderId,
        senderName: senderName,
        preview: previewOf(original),
      );

  /// نص قصير يوصف الرسالة: الصور والملفات والصوت والملصقات ليها كلام
  /// خاص بيها بدل ما تطلع فاضية.
  static String previewOf(ChatMessage message) {
    if (message.isDeleted) return 'تم حذف هذه الرسالة';
    if (message.isSticker) return 'ملصق';
    if (message.isImage) return 'صورة';
    if (message.isVideo) return 'فيديو';
    if (message.isVoice) return 'رسالة صوتية';
    if (message.isFile) {
      final name = message.attachmentName;
      return (name == null || name.isEmpty) ? 'ملف' : name;
    }
    final text = message.content.trim();
    if (text.length <= maxPreview) return text;
    return '${text.substring(0, maxPreview)}…';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': messageId,
        'sender_id': senderId,
        'sender_name': senderName,
        'preview': preview,
      };

  /// بترجّع null لو اللمحة مش موجودة أو ناقصة (رسالة قديمة اتبعتت قبل
  /// الميزة دي).
  static ReplySnapshot? fromMetadata(Map<String, dynamic>? metadata) {
    final raw = metadata?[replySnapshotKey];
    if (raw is! Map) return null;
    final id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    return ReplySnapshot(
      messageId: id,
      senderId: (raw['sender_id'] as String?) ?? '',
      senderName: (raw['sender_name'] as String?) ?? '',
      preview: (raw['preview'] as String?) ?? '',
    );
  }
}
