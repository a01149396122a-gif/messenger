import 'models/message.dart';
import '../design/numerals.dart';

/// تصدير محادثة كنص واحد: سطر لكل رسالة، بالتاريخ والوقت واسم المرسل.
///
/// المنطق هنا (مش في الشاشة) عشان يتست من غير واجهة: الشاشة بتجيب الرسايل
/// وبتنسخ الناتج، والقواعد كلها في الدالة دي.
///
/// الشكل:
///   [٢٠/١٢/٢٠٢٦ ١٠:٣٠] عبدالله: أهلاً
///   [٢٠/١٢/٢٠٢٦ ١٠:٣١] سارة: [صورة]
///
/// الرسايل المحذوفة بتظهر «[رسالة محذوفة]» — المستخدم لازم يعرف إن فيه
/// رسالة كانت هنا، مش إن السطر اختفى من غير أثر.
String buildChatTranscript({
  required List<ChatMessage> messages,
  required String meId,
  required String Function(String uid) nameOf,
  String? chatTitle,
  String meLabel = 'أنا',
}) {
  final ordered = List<ChatMessage>.from(messages)
    ..sort((a, b) => a.seq.compareTo(b.seq));
  final out = StringBuffer();
  if (chatTitle != null && chatTitle.trim().isNotEmpty) {
    out.writeln(chatTitle.trim());
    out.writeln();
  }
  for (final m in ordered) {
    final local = m.createdAt.toLocal();
    final who = m.senderId == meId ? meLabel : nameOf(m.senderId);
    out.writeln(
      '[${Ar.date(local)} ${Ar.clock(local)}] $who: ${messageExportBody(m)}',
    );
  }
  return out.toString();
}

/// نص الرسالة في التصدير: النص نفسه، أو وصف المرفق بين قوسين.
String messageExportBody(ChatMessage m) {
  if (m.isDeleted) return '[رسالة محذوفة]';
  final caption = m.content.trim();
  String media;
  if (m.isSticker) {
    media = '[ملصق]';
  } else if (m.isVoice) {
    media = '[رسالة صوتية]';
  } else if (m.isVideo) {
    media = '[فيديو]';
  } else if (m.isImage) {
    media = '[صورة]';
  } else if (m.isFile) {
    final name = m.attachmentName;
    media = (name == null || name.isEmpty) ? '[ملف]' : '[ملف: $name]';
  } else {
    return caption;
  }
  return caption.isEmpty ? media : '$media $caption';
}
