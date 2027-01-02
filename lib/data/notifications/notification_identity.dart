/// هوية المرسل في الإشعار: مين كلّم، واسم المحادثة، وهل الرسالة رسالتي أنا.
///
/// الملف ده **دارت خالص**: مفيش Flutter، ولا Supabase، ولا بلجنات. السبب إن
/// القواعد دي بتتقرر في مسار الإشعار اللي بيشتغل والتطبيق مقفول أو في
/// الـisolate الخلفي، وأي اعتماد على قايمة محادثات محمّلة أو على شبكة كان
/// بيخلّي العنوان يطلع «Kokly» بدل اسم اللي بعت (شكوى عبدالله ٣٠ ديسمبر:
/// «مش جايبه لي اصلا اسم المرسل زي وتساب»).
///
/// القاعدة اللي الملف ده بيضمنها: **العنوان مايطلعش فاضي، ومايطلعش اسم
/// التطبيق بدل اسم واحد بعت.**
library;

/// العنوان اللي بيتعرض لما مفيش أي اسم متاح خالص.
///
/// مش فاضي عن قصد: إشعار بعنوان فاضي بيدوّر زي إشعار بايظ، والمستخدم مش
/// عارف مين كلّمه. و«Kokly» أسوأ من كده: بيقول له اسم التطبيق اللي هو
/// فاتحه أصلًا، مش اسم اللي بعت.
const String notificationFallbackTitle = 'رسالة جديدة';

/// أول قيمة مش فاضية (بعد trim)، أو `null` لو كلهم فاضيين.
String? firstNonEmpty(Iterable<String?> values) {
  for (final String? value in values) {
    final String trimmed = (value ?? '').trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return null;
}

/// عنوان الإشعار.
///
/// * فردية: اسم المرسل.
/// * جروب: «اسم الجروب · اسم المرسل» — واتساب بيعمل كده، ومن غيره إشعار
///   الجروب بيبقى اسم واحد من غير ما تعرف ده أنهي جروب.
/// * مفيش اسم مرسل: اسم المحادثة (أحسن من «رسالة جديدة» — ده اللي كان
///   متوقع في التست القديم واتأكد).
/// * مفيش أي حاجة: [notificationFallbackTitle].
///
/// اسم المرسل بياخد الأولوية على اسم المحادثة في الفردية لأن اسم المحادثة
/// في الفردية هو نفسه اسم المرسل — لكن لما يبقى ناقص (قايمة محادثات لسه
/// ما اتحمّلتش، أو محادثة جديدة) بنكمّل من اسم المحادثة لو موجود.
String buildNotificationTitle({
  String senderName = '',
  String chatTitle = '',
  bool isGroup = false,
}) {
  final String sender = senderName.trim();
  final String chat = chatTitle.trim();
  if (sender.isEmpty) {
    return chat.isEmpty ? notificationFallbackTitle : chat;
  }
  if (isGroup && chat.isNotEmpty) return '$chat · $sender';
  return sender;
}

/// قراءة راية من حمولة (JSON) بشكل متسامح.
///
/// `is_group` بييجي من jsonb في البث **boolean**، ومن FCM **نص** ("1")،
/// وأي مسار تالت ممكن يبعت 1. قبل كده المقارنة كانت `== '1'` بس، فإشعار
/// الجروب كان بيتعامل كفردي والعنوان يبقى اسم المرسل لوحده.
bool flagIsTrue(Object? value) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) {
    final String text = value.trim().toLowerCase();
    return text == '1' || text == 'true' || text == 'yes';
  }
  return false;
}

/// هل الرسالة دي أنا اللي بعتها؟
///
/// `null` في أي ناحية = مش عارفين، والقرار «مش رسالتي» (إشعار زيادة أهون
/// من إشعار ضايع).
bool isOwnMessage({String? senderId, String? currentUserId}) {
  final String sender = (senderId ?? '').trim();
  final String me = (currentUserId ?? '').trim();
  if (sender.isEmpty || me.isEmpty) return false;
  return sender == me;
}

/// قرار تخطي إشعار جاي من البوش.
///
/// اتنين فحصين مستقلين، وكل واحد كفاية لوحده:
///  1. `sender_id` هو نفس المستخدم الحالي — رسالة بعتها من جهاز تاني أو من
///     نفس الحساب. ده الفحص الأساسي، لأنه بيغطي كل الأجهزة.
///  2. `client_msg_id` موجود في مفاتيح رسايل بعتها الجهاز ده. ده شبكة أمان
///     للسيرفرات القديمة اللي ممكن تبعت `sender_id` ناقص أو مختلف.
///
/// السيرفر بيستثني المرسل أصلًا (تريجر `tg_push_on_message` في patch_084،
/// و`neq user_id = sender_id` في دالة `push`). الفحص ده مش بديل عن ده —
/// هو اللي بيمنع الإشعار لو السيرفر المنشور لسه نسخة قديمة، أو لو الحمولة
/// وصلت من مسار تالت.
bool shouldSkipSelfPush({
  String? senderId,
  String? currentUserId,
  String? clientMsgId,
  Set<String> ownClientMsgIds = const <String>{},
}) {
  if (isOwnMessage(senderId: senderId, currentUserId: currentUserId)) {
    return true;
  }
  final String id = (clientMsgId ?? '').trim();
  if (id.isEmpty || ownClientMsgIds.isEmpty) return false;
  return ownClientMsgIds.contains(id);
}
