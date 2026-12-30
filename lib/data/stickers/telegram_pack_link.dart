/// لينك حزمة ملصقات تيليجرام.
///
/// المستخدم بيلصق اللينك زي ما هو من تيليجرام (`t.me/addstickers/...`)،
/// وأحيانًا من مشاركة الويب (`telegram.me`)، وأحيانًا من لينك التطبيق
/// الداخلي (`tg://addstickers?set=...`). التلاتة بيرجّعوا نفس اسم الحزمة.
library;

final RegExp _linkPattern = RegExp(
  r'^(?:https?://)?(?:www\.)?(?:t|telegram)\.(?:me|dog)/(?:addstickers|addemoji)/([A-Za-z0-9_]{1,64})/?$',
  caseSensitive: false,
);

final RegExp _schemePattern = RegExp(
  r'^tg://addstickers\?(?:.*&)?set=([A-Za-z0-9_]{1,64})(?:&.*)?$',
  caseSensitive: false,
);

final RegExp _namePattern = RegExp(r'^[A-Za-z0-9_]{1,64}$');

/// اسم الحزمة من نص المستخدم، أو null لو النص مش لينك حزمة.
///
/// المسافات حوالين النص بتتشال، واللينك بيتبعت زي ما هو في المحادثة
/// (تيليجرام بيرفقه بمسافة أو سطر جديد في الآخر).
String? parseTelegramPackLink(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final byScheme = _schemePattern.firstMatch(text);
  if (byScheme != null) return byScheme.group(1);
  final byLink = _linkPattern.firstMatch(text);
  if (byLink != null) return byLink.group(1);
  // اسم الحزمة لوحده (بدون لينك) مقبول: المستخدم بيلاقيه في تيليجرام
  // وبيلصقه، ورفضه هنا بيخليه يدوّر على اللينك الكامل من غير سبب.
  if (_namePattern.hasMatch(text)) return text;
  return null;
}

/// رابط الحزمة الرسمي من اسم الحزمة (للعرض في الواجهة والتأكيد).
String telegramPackUrl(String setName) => 'https://t.me/addstickers/$setName';
