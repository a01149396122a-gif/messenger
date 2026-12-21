/// نص معاينة آخر رسالة في صف المحادثة — حساب واحد في مكان واحد.
///
/// سبب وجود الملف: المعاينة كانت بتتبني في الشاشة بجمع نص، فطلع منها
/// نقطتين ورا بعض («عضو: عمر: أنا جاي بعد شوية») لما نص الرسالة نفسه كان
/// بيبدأ باسم، وفاصلة إنجليزي في نص عربي.
library;

/// بيحوّل الفاصلة اللاتينية لعربية لما تكون فاصلة نص فعلًا.
///
/// الأرقام مستثناة: «١,٠٠٠» لازم تفضل زي ما هي، والفاصلة اللي بين رقمين
/// دي فاصلة أرقام مش ترقيم.
String arabicComma(String raw) {
  final out = StringBuffer();
  for (var i = 0; i < raw.length; i++) {
    final ch = raw[i];
    if (ch == ',') {
      final before = i > 0 ? raw.codeUnitAt(i - 1) : 0;
      final after = i + 1 < raw.length ? raw.codeUnitAt(i + 1) : 0;
      final isDigit = before >= 0x30 && before <= 0x39 && after >= 0x30 && after <= 0x39;
      out.write(isDigit ? ch : '،');
    } else {
      out.write(ch);
    }
  }
  return out.toString();
}

/// بيشيل بادئة «اسم: » من أول الرسالة لو الاسم ده اسم عضو في المحادثة.
///
/// الشاشة بتحط اسم المرسل بنفسها في المحادثات الجماعية، فلو الرسالة نفسها
/// كانت بادئة باسم، كانت النتيجة نقطتين ورا بعض. الشرط إن الاسم يكون عضو
/// فعلي عشان ما نشيلش نص من رسالة زي «تمام: نكمل بكرة».
String stripMemberPrefix(String raw, Iterable<String> memberNames) {
  final text = raw.trimLeft();
  final colon = text.indexOf(':');
  if (colon <= 0) return raw;
  final head = text.substring(0, colon).trim();
  if (head.isEmpty) return raw;
  for (final name in memberNames) {
    final n = name.trim();
    if (n.isEmpty) continue;
    if (head == n) return text.substring(colon + 1).trimLeft();
  }
  return raw;
}

/// المعاينة النهائية: بادئة مكرّرة بتتشال، والفاصلة بتتعرب، وسطر واحد.
String previewText(String raw, {Iterable<String> memberNames = const <String>[]}) {
  return arabicComma(stripMemberPrefix(raw, memberNames));
}
