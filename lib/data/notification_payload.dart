import 'dart:convert';

/// حمولة الإشعار (payload).
///
/// قبل كده كانت `chatId` لوحده، وده كان كفاية للدوس اللي بيفتح المحادثة.
/// الرد والكتم من الإشعار محتاجين أكتر من كده: المحادثة، والرسالة اللي
/// الإشعار عنها (عشان منع التكرار)، ورقم الرسالة (seq).
///
/// عشان الإشعارات القديمة اللي لسه في اللوحة تفضل شغالة، [decode] بيقرا
/// النص الخام على إنه chatId لو مش JSON.
class NotificationPayload {
  const NotificationPayload({
    required this.chatId,
    this.messageId,
    this.seq,
    this.title,
  });

  final String chatId;
  final String? messageId;
  final int? seq;

  /// عنوان الإشعار وقت العرض — الرد بيستخدمه وهو مش عارف المحادثة
  /// (مفيش قايمة محادثات في محرك الخلفية).
  final String? title;

  String encode() => jsonEncode(<String, Object?>{
        'v': 1,
        'chat_id': chatId,
        if (messageId != null && messageId!.isNotEmpty) 'message_id': messageId,
        if (seq != null) 'seq': seq,
        if (title != null && title!.isNotEmpty) 'title': title,
      });

  static NotificationPayload? decode(String? raw) {
    final text = raw?.trim();
    if (text == null || text.isEmpty) return null;
    if (text.startsWith('{')) {
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) {
          final chatId = decoded['chat_id'] ?? decoded['chatId'];
          final id = chatId?.toString().trim();
          if (id != null && id.isNotEmpty) {
            return NotificationPayload(
              chatId: id,
              messageId: decoded['message_id']?.toString(),
              seq: (decoded['seq'] as num?)?.toInt(),
              title: decoded['title']?.toString(),
            );
          }
        }
      } catch (_) {
        // مش JSON سليم — بنكمل على المسار القديم تحت
      }
    }
    return NotificationPayload(chatId: text);
  }
}
