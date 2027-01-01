import 'package:flutter/material.dart';

/// تعبير «المنشن»: @ متبوعة بـ ٢–٣٢ حرف/رقم/underscore.
///
/// الـ lookbehind مقصود: `ahmed@example.com` إيميل مش منشن، فالحرف اللي قبل
/// @ لازم ما يكونش جزء من كلمة. من غير الشرط ده كل إيميل بيتلوّن كأنه منشن.
final RegExp mentionPattern = RegExp(r'(?<![\w@])@([A-Za-z0-9_]{2,32})');

/// هل النص فيه منشن لصاحب اسم المستخدم [username]؟
///
/// المقارنة بحروف صغيرة لأن أسماء المستخدمين في التطبيق كلها lowercase،
/// بس النص اللي جاي من الكيبورد ممكن يكون فيه حروف كبيرة.
bool mentionsUser(String text, String username) {
  final name = username.trim().toLowerCase();
  if (name.isEmpty) return false;
  for (final match in mentionPattern.allMatches(text)) {
    if ((match.group(1) ?? '').toLowerCase() == name) return true;
  }
  return false;
}

/// أسماء المستخدمين المذكورة في النص (بدون @، وبحروف صغيرة، بدون تكرار).
List<String> mentionedUsernames(String text) {
  final seen = <String>{};
  for (final match in mentionPattern.allMatches(text)) {
    final name = (match.group(1) ?? '').toLowerCase();
    if (name.isNotEmpty) seen.add(name);
  }
  return seen.toList(growable: false);
}

/// قطع النص للعرض: الأجزاء العادية بستايل [base]، وكل @username بستايل
/// [mention]. النص نفسه ما بيتغيرش حرف — التلوين عرض بس.
List<TextSpan> mentionSpans(
  String text, {
  required TextStyle base,
  required TextStyle mention,
}) {
  final spans = <TextSpan>[];
  var start = 0;
  for (final match in mentionPattern.allMatches(text)) {
    if (match.start > start) {
      spans.add(TextSpan(text: text.substring(start, match.start), style: base));
    }
    spans.add(TextSpan(text: match.group(0), style: mention));
    start = match.end;
  }
  if (start < text.length) {
    spans.add(TextSpan(text: text.substring(start), style: base));
  }
  return spans;
}
