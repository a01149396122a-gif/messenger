/// أرقام شاشة «تفاصيل الرسالة» — من `res/layout/0x7f0e0f00.xml` (`message_details`).
abstract final class MessageDetailsTokens {
  const MessageDetailsTokens._();

  /// ارتفاع الشريط العلوي `message_details_header_background` = 54dp.
  static const double headerHeight = 54;

  /// حشوة المحتوى الجانبية `0x7f071420` = 8dp، والسفلية `0x7f07140e` = 16dp.
  static const double contentPadH = 8;
  static const double contentPadBottom = 16;

  /// عمود العنوان في الصف: مفيش له رقم في الـAPK (الـlayout بيستخدم wrap_content)،
  /// فده عرض ثابت عندنا عشان القيم تتساوى على عمود واحد.
  static const double labelColumn = 96;
}
