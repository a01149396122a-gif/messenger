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

/// ترجمة نص خطأ السيرفر، أو `null` لو مش من الحالات المعروفة.
String? serverMessageArabic(String? raw) {
  if (raw == null) return null;
  final String text = raw.toLowerCase();
  if (text.contains('edit window closed')) {
    return 'وقت التعديل خلص — الرسالة مبقاش ينفع تتعدّل.';
  }
  if (text.contains('delete window closed')) {
    return 'وقت الحذف للجميع خلص — ينفع تحذفها عندك بس.';
  }
  if (text.contains('only text messages can be edited')) {
    return 'الرسايل النصية بس هي اللي بتتعدّل.';
  }
  if (text.contains('empty content')) {
    return 'الرسالة فاضية — اكتب حاجة الأول.';
  }
  if (text.contains('too many requests')) {
    return 'طلبات كتير في وقت قصير — استنى شوية وجرّب تاني.';
  }
  return null;
}
