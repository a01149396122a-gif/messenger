import '../design/numerals.dart';

/// سرعات تشغيل الفيديو في المشغّل الكامل.
///
/// نفس فكرة سرعات الرسايل الصوتية (`VoiceService.speeds`): قايمة قصيرة
/// بتتلف بالدوس، ومفيش إعداد بيتحفظ — السرعة قرار للحظة دي بس، ولو
/// المستخدم قفل المشغّل وفتح فيديو تاني بيرجع لـ١×.
///
/// منطق اللف والتسمية هنا (مش جوّه الشاشة) عشان يتست بحاله من غير
/// ما نفتح مشغّل فيديو حقيقي.
abstract final class PlaybackSpeed {
  const PlaybackSpeed._();

  /// السرعات بالترتيب اللي بتتلف بيه: عادي ← أسرع ← أسرع.
  static const List<double> steps = <double>[1.0, 1.5, 2.0];

  /// السرعة اللي بعد [current]. أي قيمة مش من القايمة بترجع لأول واحدة
  /// (يعني أول دوسة على سرعة غريبة بتبدأ من ١×).
  static double next(double current) {
    final index = steps.indexOf(current);
    if (index < 0) return steps.first;
    return steps[(index + 1) % steps.length];
  }

  /// «١×» / «١.٥×» — أرقام عربية-هندية زي باقي التطبيق.
  static String label(double speed) {
    if (speed == speed.roundToDouble()) return '${Ar.number(speed.round())}×';
    return '${Ar.digits(speed.toStringAsFixed(1))}×';
  }
}
