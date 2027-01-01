// بحث الملصقات بالعربي: أسماء ملفات Fluent إنجليزي، فالكلمات العربية
// بتيجي من assets/stickers/fluent_keywords_ar.json مع مطابقة الجذور.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/features/chat/sticker_keywords.dart';

void main() {
  final raw =
      File('assets/stickers/fluent_keywords_ar.json').readAsStringSync();
  final keywords = StickerKeywords.parse(raw);

  test('ملف الكلمات موجود وفيه الست جذوع', () {
    for (final stem in <String>[
      'approve',
      'greet',
      'laugh',
      'love',
      'sad',
      'surprise',
    ]) {
      expect(keywords.stems.containsKey(stem), isTrue, reason: stem);
      expect(keywords.stems[stem], isNotEmpty, reason: stem);
    }
  });

  test('كلمة عربية تطابق ملصق اسمه إنجليزي', () {
    expect(keywords.matches('fluent/approve_01', 'موافق'), isTrue);
    expect(keywords.matches('approve_03', 'تمام'), isTrue);
    expect(keywords.matches('sad_02', 'زعلان'), isTrue);
  });

  test('الجذور: القلب وقلوب يوصلوا لملصقات قلب', () {
    expect(keywords.matches('love_02', 'القلب'), isTrue);
    expect(keywords.matches('love_02', 'قلوب'), isTrue);
    expect(keywords.matches('love_02', 'حبيب'), isTrue);
  });

  test('تطبيع: التشكيل و«ال» و«ة»', () {
    expect(StickerKeywords.normalizeArabic('الْقَلْب'), 'قلب');
    expect(StickerKeywords.normalizeArabic('مفاجأة'), 'مفاجاه');
  });

  test('كلمة مالهاش علاقة ما بتطابقش', () {
    expect(keywords.matches('sad_01', 'سيارة'), isFalse);
    expect(keywords.matches('approve_01', 'قهوة'), isFalse);
  });

  test('استعلام فاضي ما بيطابقش حاجة', () {
    expect(keywords.matches('love_01', '   '), isFalse);
  });
}
