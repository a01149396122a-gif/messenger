/// حدود حجم الرسالة الواحدة — رقم واحد بيستخدمه العميل والسيرفر.
///
/// النص: نفس حد القيد `messages_content_len` في الداتابيز (١..٤٠٠٠ حرف)،
/// فالسقف هنا مش اختراع من العميل — هو نفس اللي السيرفر بيرفضه.
///
/// الـmetadata: سقف لحجم الـJSON اللي بيتحفظ مع الرسالة (مسار المرفق،
/// اسمه، مقاسه، موجة الصوت، المصغّرة…). الرسالة الواحدة بتتنزّل وتترسم
/// عند كل عضو في المحادثة، فسقف صغير هنا بيحمي أجهزة كل الأعضاء من
/// رسالة واحدة ضخمة.
library;

import 'dart:convert';

/// أقصى طول لنص الرسالة — نفس `messages_content_len` في السيرفر.
const int kMaxMessageLength = 4000;

/// أقصى حجم للـmetadata بعد تحويلها JSON، بالبايت.
const int kMaxMessageMetadataBytes = 8 * 1024;

/// الرسالة اترفضت قبل ما تتبعت لأن حجمها أكبر من الحد.
///
/// نوع لوحده عشان الواجهة تقول السبب للمستخدم بدل «حصل خطأ غير متوقع»،
/// وعشان الاختبارات تتأكد إن الرفض من الحد مش من الشبكة.
class MessageRejected implements Exception {
  const MessageRejected(this.message);

  /// رسالة عربية جاهزة للعرض.
  final String message;

  @override
  String toString() => message;
}

/// الـmetadata في حدود الحجم؟
///
/// بنقيس الـJSON الناتج بالبايت (مش طول الخريطة): المفاتيح والقيم كلها
/// بتتحفظ مع الصف وتتنزّل معاه، والقيمة الطويلة هي المشكلة مش عدد المفاتيح.
bool metadataWithinLimit(Map<String, dynamic>? metadata) {
  if (metadata == null || metadata.isEmpty) return true;
  try {
    return utf8.encode(jsonEncode(metadata)).length <= kMaxMessageMetadataBytes;
  } on JsonUnsupportedObjectError {
    // قيمة مش قابلة للتحويل لـJSON: مش هتتحفظ صح أصلًا، فبترفض.
    return false;
  }
}
