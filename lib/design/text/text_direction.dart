import 'dart:ui' show TextDirection;

// اتجاه النص من أول حرف قوي: دالة عامة على النص، مكانها هنا مش في ثيم
// الحالات. الحالات والشات والبطاقات كلهم بيحتاجوها، ووجودها في
// `theme/status_tokens.dart` كان بيخلي كل واحد يعمل نسخة عنده.

/// اتجاه اسم من أول حرف قوي: عربي ⇒ rtl، لاتيني ⇒ ltr.
///
/// مهم للـellipsis: اسم لاتيني داخل فقرة RTL بيتقصّر من أوله («…webte») بدل
/// آخره. لما الاتجاه يتبع النص نفسه، القص بيحصل في المكان المتوقع.
TextDirection statusTextDirection(String text) {
  for (final unit in text.codeUnits) {
    if (unit >= 0x0590 && unit <= 0x08FF) return TextDirection.rtl;
    if ((unit >= 0x41 && unit <= 0x5A) || (unit >= 0x61 && unit <= 0x7A)) {
      return TextDirection.ltr;
    }
  }
  return TextDirection.rtl;
}
