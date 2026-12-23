/// أعمدة جدول `messages` اللي الكلاينت بيقراها، في مكان واحد.
///
/// سبب وجودها: `.select()` من غير قايمة بترجّع الصف كله — كل صفحة مزامنة
/// وكل رسالة واردة بتدفع تمن أعمدة مش مستخدمة. والقايمة المحددة لازم تشمل
/// كل مفتاح بيقراه `ChatMessage.fromMap`؛ أي عمود ناقص بيقع null بصمت
/// (محتوى، ميتاداتا، وقت، حالة الحذف) من غير أي خطأ.
library;

/// كل الأعمدة اللي [ChatMessage.fromMap] بيقراها — راجعها مع fromMap في
/// `lib/data/models/message.dart` قبل أي تعديل.
const String kMessageColumns =
    'id, chat_id, seq, sender_id, content, type, created_at, edited_at, '
    'deleted_at, expires_at, revision, reply_to, client_msg_id, metadata';

/// الأعمدة اللي بيسيبها السيرفر بعد الإرسال.
///
/// الباقي إحنا شايلينه في الـpayload اللي بعتناه (محتوى، ميتاداتا، نوع،
/// client_msg_id، reply_to)، فمفيش داعي نستلمه تاني ونكتب فوق اللي معانا.
const String kGeneratedMessageColumns =
    'id, seq, revision, created_at, edited_at, deleted_at, expires_at';
