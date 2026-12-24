/// أرقام شاشة جهات الاتصال — من `res/layout/0x7f0e0522.xml` (`contactpicker_row`).
abstract final class ContactsTokens {
  const ContactsTokens._();

  /// `contactpicker_row_container` minHeight = `0x7f070507`.
  static const double rowMinHeight = 84;

  /// `paddingRight` = `0x7f07093a` (والتناظر شمال).
  static const double rowPadH = 16;

  /// `contactpicker_row_photo` = `0x7f0703a4`.
  static const double rowAvatar = 48;

  /// سمك مؤشر التحميل في القايمة.
  static const double loaderStroke = 2;

  /// مربع مؤشر التحميل في زرار الاستيراد.
  static const double loaderBox = 20;

  /// ارتفاع فاصل القسم (عنوان مجموعة أو حرف فهرس) — واحد لكل الفواصل
  /// عشان ما يطلعش فاصل أطول من التاني حسب اللي بعده.
  static const double sectionHeaderHeight = 32;

  /// قطر صورة الجهة في الصف (واتساب الحقيقي أكبر من ٤٨ شوية).
  static const double avatarSize = 52;
}
