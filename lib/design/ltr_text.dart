import 'package:flutter/material.dart';

/// عزل النص اللاتيني جوه جملة عربية.
///
/// السبب: «نسخة \u20660.3.139+191\u2069» من غير عزل بتتقلب لـ«191+0.3.139»
/// أو بيتحرك الـ«+» لآخر السطر، ورقم التليفون بيتقطع على الشرطة. الحل مش
/// `Directionality` (ده بيقلب السطر كله) — الحل محرفا العزل:
/// U+2066 (FSI) قبل النص وU+2069 (PDI) بعده، فالمحارف اللاتينية بتتقري
/// من الشمال لليمين والجملة العربية حوالينها بتفضل من اليمين للشمال.
///
/// نفس الطريقة مستخدمة يدويًا في settings_screen.dart:333 و
/// update_banner.dart:127 و call_diagnostics.dart:284 — الملف ده بيجمعها
/// في مكان واحد.
abstract final class Ltr {
  const Ltr._();

  static const String _fsi = '\u2066';
  static const String _pdi = '\u2069';

  /// بيلف النص كله بعزل LTR.
  static String isolate(String value) => '$_fsi$value$_pdi';

  /// @username، رقم تليفون، أو رقم إصدار — الحاجات اللي بتتقلب في RTL.
  static final RegExp _tokens = RegExp(
    r'(@[A-Za-z0-9_.]{2,})'
    r'|(\+?\d[\d\s\-()]{4,}\d)'
    r'|(\b\d+(?:\.\d+){1,3}(?:\+\d+)?\b)',
  );

  /// بيعزل كل لاتيني جوه النص ويسيب العربي زي ما هو.
  static String inline(String text) =>
      text.replaceAllMapped(_tokens, (Match m) => isolate(m[0]!));

  /// بيشيل علامات العزل من نص جاي من السيرفر (نسخة قديمة مثلًا) قبل
  /// ما نلفّه من جديد.
  static String strip(String text) =>
      text.replaceAll(_fsi, '').replaceAll(_pdi, '');
}

/// `Text` بيعزل محتواه. للاسم المستعار ورقم الإصدار والسطر اللي كله
/// لاتيني؛ للنص المختلط استخدم `LtrText.inline`.
class LtrText extends StatelessWidget {
  const LtrText(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
    this.inline = false,
  });

  /// نسخة النص المختلط: بتعزل @username وأرقام التليفون والإصدارات بس.
  const LtrText.inline(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.maxLines,
    this.overflow = TextOverflow.ellipsis,
  }) : inline = true;

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow overflow;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    return Text(
      inline ? Ltr.inline(Ltr.strip(text)) : Ltr.isolate(Ltr.strip(text)),
      style: style,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
