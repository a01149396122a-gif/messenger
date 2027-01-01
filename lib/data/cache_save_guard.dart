/// تنسيق حفظ كاش المحادثة على القرص: الرسايل الأول، والـrevision بعدها.
///
/// الـrevision معناه «أنا استلمت لحد هنا». لو اتكتب على القرص والرسايل ما
/// اتكتبتش (التطبيق اتقفل في النص)، المزامنة الجاية بتفترض إن كل اللي قبل
/// الـrevision متخزّن وتتخطّاه — والرسايل دي تضيع للأبد. عشان كده الحفظ
/// ماشي على قاعدتين:
///
/// 1) الـrevision ما يتكتبش غير بعد ما حفظ الرسايل ينجح، وبنفس اللقطة.
/// 2) كل حفظ بياخد [epoch]؛ لو حفظ أحدث بدأ قبل ما القديم يخلّص، القديم
///    بيسيب الكتابة للأحدث — وإلا لقطة قديمة كانت هتكتب revision أقدم فوق
///    الأحدث.
class CacheSaveGuard {
  int _epoch = 0;

  /// عدد اللقطات اللي اتبدأت — بيتشاف في الاختبارات.
  int get epoch => _epoch;

  /// بيحفظ لقطة واحدة: رسايل، وبعدها الـrevision.
  ///
  /// بيرجّع `true` لو الـrevision اتكتب فعلًا.
  Future<bool> save({
    required Future<bool> Function() saveMessages,
    required int revision,
    required Future<void> Function(int revision) saveRevision,
  }) async {
    final epoch = ++_epoch;
    final ok = await saveMessages();
    // الرسايل ما اتكتبتش: الـrevision ما يتكتبش، وإلا المزامنة تتخطّى
    // رسايل مش موجودة على القرص.
    if (!ok) return false;
    // فيه حفظ أحدث بدأ: هو شايل لقطة أطزج، وهو اللي يكتب الـrevision.
    if (epoch != _epoch) return false;
    await saveRevision(revision);
    return true;
  }
}
