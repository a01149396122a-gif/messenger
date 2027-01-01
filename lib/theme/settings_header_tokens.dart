/// مقاسات هيدر الإعدادات (الغلاف + الأفاتار المتداخل).
///
/// الأفاتار ٦٤dp من الـAPK: `0x7f070dab` في `res/layout/0x7f0e132c.xml`.
/// ارتفاع الغلاف مش موجود في الـAPK (تصميم الغلاف أحدث من البيلد اللي
/// معانا)، ومأخوذ من نسبة الفريم في فيديو المرجع (فريم ١٠٤) وبيمرّ من
/// مكان واحد عشان يتظبط بسهولة.
abstract final class SettingsHeaderMetrics {
  const SettingsHeaderMetrics._();

  /// قطر الأفاتار — مقيس من فريم ١٠٤ على عرض ٤١٢ (~٩٥px ≈ ٨٤dp).
  static const double avatar = 84;

  /// سمك الحد اللي بيفصل الأفاتار عن الغلاف.
  static const double avatarBorder = 3;

  /// ارتفاع الغلاف — من نفس الفريم (~١٣٥px على ٤١٢ ≈ ١٢٠dp).
  static const double coverHeight = 120;

  /// نفس الغلاف على شاشة قصيرة (موبايل أفقي 568×320): ١٢٠ + الأفاتار
  /// والاسم بياخدوا الشاشة كلها، فمش بيبان ولا صف إعدادات واحد.
  static const double coverHeightCompact = 56;

  /// الأفاتار على شاشة قصيرة — بيتصغّر مع الغلاف عشان النسبة تفضل زيها.
  static const double avatarCompact = 56;

  /// المسافة بين الأفاتار والاسم.
  static const double nameGap = 10;

  /// المسافة بين الاسم و@username (وبينه وبين النبذة).
  static const double usernameGap = 4;

  /// حشو النبذة من الجنب.
  static const double aboutInset = 32;

  /// مقاس سهم التوسيع.
  static const double chevronSize = 22;

  /// المسافة تحت الهيدر.
  static const double bottomGap = 8;
}
