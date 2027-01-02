/// قرار المصالحة لرسالة مصيرها مش معروف.
///
/// الخلفية (OUTBOX-003): الرسالة اللي في حالة «بتتبعت» بيسأل عليها الشات
/// (`_reconcilePending`) عشان يعرف وصلت ولا لأ. النداء ممكن يرمي (شبكة،
/// مهلة ١٠ ثواني) — وده **مش إجابة**. قبل كده كل خطأ شبكة كان بيتحسب
/// «مرة»، وبعد ٣ مرات الرسالة كانت بتتعلّم «فشلت» نهائيًا: علامة كدابة على
/// رسالة ممكن تكون وصلت، أو رسالة هتتبعت تاني وتتكرر.
///
/// القاعدة بقت في مكان واحد قابل للاختبار بدل ما تكون متفرقة جوه الودجت.
library;

enum ReconcileAction {
  /// سيبها زي ما هي: الطابور هو اللي يقرر مصيرها.
  keepWaiting,

  /// السيرفر قال صريح إنها مش موجودة، ومش في الطابور، وتكرر كفاية.
  markFailed,
}

/// [error]: النداء رمى (شبكة/مهلة) — مفيش إجابة.
/// [serverSaysMissing]: السيرفر رد صريح إن مفيش صف بالـclientMsgId.
/// [inOutbox]: الرسالة لسه في طابور الإرسال.
/// [previousMisses]: عدد المرات اللي السيرفر قال فيها «مش موجودة» قبل كده.
ReconcileAction reconcileDecision({
  required bool error,
  required bool serverSaysMissing,
  required bool inOutbox,
  required int previousMisses,
  int maxMisses = 3,
}) {
  // خطأ مش إجابة: مصير مجهول، مفيش عدّ ولا حكم.
  if (error) return ReconcileAction.keepWaiting;
  // لسه في الطابور: هتتبعت، مفيش داعي لأي حكم.
  if (inOutbox) return ReconcileAction.keepWaiting;
  // السيرفر لسه ما قالش «مش موجودة».
  if (!serverSaysMissing) return ReconcileAction.keepWaiting;
  return previousMisses + 1 >= maxMisses
      ? ReconcileAction.markFailed
      : ReconcileAction.keepWaiting;
}
