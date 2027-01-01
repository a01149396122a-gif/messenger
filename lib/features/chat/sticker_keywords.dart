import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// كلمات البحث العربية للملصقات — ملف بيانات، مش hardcoded في الويدجت.
///
/// الملصقات المدمجة (Fluent) أسماء ملفاتها إنجليزي (`approve_01.webp`)،
/// فالبحث بالعربي كان بيرجع صفر دايمًا حتى بعد ما البحث اتظبط على اسم
/// الملصق. الملف `assets/stickers/fluent_keywords_ar.json` بيربط كل جذع
/// اسم (approve / greet / laugh / love / sad / surprise) بكلمات عربية،
/// وبيتحمّل **مرة واحدة** في أول فتح للشيت.
///
/// المطابقة مش حرفية: فيه تطبيع عربي (تشكيل، أ/إ/آ ← ا، ى ← ي، ة ← ه،
/// وشيل «ال» و«و» و«ب» و«ل» من الأول) ومقارنة بالجذر التقريبي (أول ٣
/// حروف) — عشان «القلب» و«قلوب» يوصلوا لملصقات «قلب».
class StickerKeywords {
  StickerKeywords(this.stems);

  /// جذع اسم الملصق ← الكلمات العربية المقبولة.
  final Map<String, List<String>> stems;

  static const String assetPath = 'assets/stickers/fluent_keywords_ar.json';

  static Future<StickerKeywords> load() async {
    final raw = await rootBundle.loadString(assetPath);
    return parse(raw);
  }

  /// بناء من نص JSON — منفصل عن `load` عشان يتست من غير bundle.
  static StickerKeywords parse(String raw) {
    final decoded = jsonDecode(raw);
    final stems = <String, List<String>>{};
    if (decoded is Map && decoded['stems'] is Map) {
      for (final entry in (decoded['stems'] as Map).entries) {
        final key = entry.key.toString().toLowerCase();
        final value = entry.value;
        if (value is List) {
          stems[key] = <String>[
            for (final word in value)
              if (word is String && word.trim().isNotEmpty) word.trim(),
          ];
        }
      }
    }
    return StickerKeywords(stems);
  }

  /// هل الملصق ده بيطابق البحث العربي؟
  bool matches(String stickerId, String query) {
    final q = normalizeArabic(query);
    if (q.isEmpty) return false;
    final id = stickerId.toLowerCase();
    for (final entry in stems.entries) {
      // اسم الملف الإنجليزي هو المفتاح: `fluent/approve_01` و
      // `approve_01.webp` الاتنين فيهم `approve`.
      if (!id.contains(entry.key)) continue;
      for (final word in entry.value) {
        if (_wordMatches(q, normalizeArabic(word))) return true;
      }
    }
    return false;
  }

  static bool _wordMatches(String query, String word) {
    if (word.isEmpty) return false;
    if (word == query || word.contains(query) || query.contains(word)) {
      return true;
    }
    // جذر تقريبي: أول ٣ حروف. «قلوب» و«قلب» بيقابلوا بعض من هنا.
    final qRoot = arabicRoot(query);
    final wRoot = arabicRoot(word);
    return qRoot.length >= 3 && qRoot == wRoot;
  }

  /// تطبيع عربي للبحث: تشكيل، أ/إ/آ ← ا، ى ← ي، ة ← ه، ؤ ← و، ئ ← ي،
  /// وشيل «ال» من الأول.
  static String normalizeArabic(String input) {
    var text = input.trim().toLowerCase();
    // التشكيل والتطويل.
    text = text.replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '');
    text = text
        .replaceAll(RegExp('[أإآٱ]'), 'ا')
        .replaceAll('ى', 'ي')
        .replaceAll('ة', 'ه')
        .replaceAll('ؤ', 'و')
        .replaceAll('ئ', 'ي');
    // «ال» التعريف: القلب ← قلب.
    if (text.length > 3 && text.startsWith('ال')) text = text.substring(2);
    return text;
  }

  /// جذر تقريبي للعربي: بعد التطبيع، شيل حرف جر واحد من الأول لو الكلمة
  /// طويلة، وشيل حروف المد (ا/و/ي) من النص، وبعدها خد أول ٣ حروف.
  ///
  /// «قلوب» → قلب، «حبيب» → حب، «القلب» → قلب: التلاتة بيقابلوا بعض.
  static String arabicRoot(String input) {
    var text = normalizeArabic(input);
    if (text.length > 4 && 'وبلفك'.contains(text[0])) text = text.substring(1);
    if (text.length > 3) {
      final first = text[0];
      final rest = text.substring(1).replaceAll(RegExp('[اوي]'), '');
      text = first + rest;
    }
    return text.length <= 3 ? text : text.substring(0, 3);
  }
}
