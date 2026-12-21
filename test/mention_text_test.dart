import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/mention_text.dart';

void main() {
  group('المنشن في النص', () {
    test('أسماء المستخدمين المذكورة بتتطلع من غير @', () {
      expect(
        mentionedUsernames('يا @ahmed و @Sara_92 شوفوا ده'),
        containsAll(<String>['ahmed', 'sara_92']),
      );
    });

    test('الإيميل مش منشن', () {
      expect(mentionedUsernames('راسلني على ahmed@example.com'), isEmpty);
    });

    test('@ في أول النص بتنحسب', () {
      expect(mentionedUsernames('@ahmed تمام'), <String>['ahmed']);
    });

    test('mentionsUser بيقارن بحروف صغيرة', () {
      expect(mentionsUser('صباح الخير @Ahmed', 'ahmed'), isTrue);
      expect(mentionsUser('صباح الخير @ahmed', 'sara'), isFalse);
    });

    test('mentionSpans ما بتغيّرش النص الأصلي', () {
      const text = 'كلام @ahmed وبعدين كلام';
      final spans = mentionSpans(
        text,
        base: const TextStyle(),
        mention: const TextStyle(fontWeight: FontWeight.w700),
      );
      expect(spans.map((s) => s.text).join(), text);
      expect(spans.where((s) => s.style?.fontWeight == FontWeight.w700).length, 1);
    });

    test('نص مفيهوش منشن بيرجع قطعة واحدة', () {
      final spans = mentionSpans(
        'مفيش منشن هنا',
        base: const TextStyle(),
        mention: const TextStyle(fontWeight: FontWeight.w700),
      );
      expect(spans.length, 1);
    });
  });
}
