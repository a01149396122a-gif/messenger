/// رسايل السيرفر اللي بترجع كنص إنجليزي جوه خطأ، وترجمتها للمستخدم.
///
/// دوال التعديل والحذف بترفض بـ`raise exception '...'` (كود 22023)،
/// فالنص الإنجليزي كان بيوصل للمستخدم زي ما هو أو بيتحوّل لـ«حصل خطأ غير
/// متوقع» / «الحاجة دي موجودة بالفعل» — والتانية بتقول له إن الرسالة
/// القديمة اللي بيحاول يحذفها «موجودة بالفعل»، وده مش معناها.
library;

/// الرسالة اتغيّرت/اتشالت على السيرفر (أو النافذة الزمنية قفلت).
///
/// نوع لوحده عشان اللي بينادي يفرّقه عن انقطاع الشبكة: تعديل رسالة مش
/// موجودة مش حاجة تتحفظ في الطابور وتتبعت لما النت يرجع.
class MessageGoneException implements Exception {
  MessageGoneException(this.message);

  final String message;

  @override
  String toString() => 'MessageGoneException: $message';
}

/// نص «وقت التعديل خلص» للمستخدم.
const String editWindowClosedText =
    'وقت التعديل خلص — الرسالة مبقاش ينفع تتعدّل.';

/// نص «وقت الحذف للجميع خلص» للمستخدم.
const String deleteWindowClosedText =
    'وقت الحذف للجميع خلص — ينفع تحذفها عندك بس.';

/// بداية محادثة مع حساب محظور (`create_direct_chat`).
///
/// الدالة بترفض بكود 42501 ومعاها النص العربي ده. بنطابق على **النص** مش
/// على الكود: 42501 هو كود RLS كمان، فمطابقة الكود كانت هتقول «مش مسموح
/// لك تعمل العملية دي» لأي رفض صلاحيات تاني — والنص هنا بيقول السبب
/// الحقيقي (إن الطرف التاني حاظرك أو إنك حاظره).
const String chatWithBlockedUserText =
    'مش مسموح تبدأ محادثة مع المستخدم ده';

/// الفعل اترفض لأن الرسالة مش موجودة/مش بتاعتك/النافذة قفلت — سواء جاله
/// من `MessageGoneException` (مسار الـRPC بيرجّع false) أو من `StateError`
/// اللي بترميه نسخة أقدم من الريبو. الاتنين نفس المعنى للمستخدم، وممنوع
/// يتقال عليه «حصل خطأ غير متوقع».
bool isMessageGone(Object error) {
  if (error is MessageGoneException) return true;
  if (error is StateError) {
    final String text = error.toString().toLowerCase();
    return text.contains('تحذف الرسالة') ||
        text.contains('تعدّل الرسالة') ||
        text.contains('edit window') ||
        text.contains('delete window');
  }
  return false;
}

/// ترجمة نص خطأ السيرفر، أو `null` لو مش من الحالات المعروفة.
String? serverMessageArabic(String? raw) {
  if (raw == null) return null;
  final String text = raw.toLowerCase();
  if (text.contains('edit window closed')) return editWindowClosedText;
  if (text.contains('delete window closed')) return deleteWindowClosedText;
  if (text.contains('only text messages can be edited')) {
    return 'الرسايل النصية بس هي اللي بتتعدّل.';
  }
  if (text.contains('empty content')) {
    return 'الرسالة فاضية — اكتب حاجة الأول.';
  }
  if (text.contains('too many requests')) {
    return 'طلبات كتير في وقت قصير — استنى شوية وجرّب تاني.';
  }
  if (text.contains('مش مسموح تبدأ محادثة')) {
    return chatWithBlockedUserText;
  }
  return null;
}
