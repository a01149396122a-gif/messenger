import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/link_text.dart';

/// الروابط في الرسايل كانت نص عادي مش قابل للدوس. الدالة دي بتحدد اللينك
/// جوه النص؛ الاختبارات بتثبّت الحالات اللي بتكسر التلوين الساذج.
void main() {
  test('نص من غير روابط: مقطع واحد زي ما هو', () {
    expect(splitLinks('تمام، نتقابل الساعة ٧').length, 1);
    expect(splitLinks('تمام، نتقابل الساعة ٧').first.isLink, isFalse);
  });

  test('لينك في وسط نص عربي', () {
    final runs = splitLinks('شوف ده https://example.com/a?b=1 وبعدين كلمني');
    expect(runs.map((r) => r.isLink).toList(), <bool>[false, true, false]);
    expect(runs[1].text, 'https://example.com/a?b=1');
    expect(runs[2].text, ' وبعدين كلمني');
  });

  test('نقطة آخر الجملة مش جزء من اللينك', () {
    final runs = splitLinks('الرابط https://example.com/x.');
    expect(runs[1].text, 'https://example.com/x');
    expect(runs[2].text, '.');
  });

  test('www. من غير بروتوكول', () {
    final runs = splitLinks('www.example.com');
    expect(runs.single.isLink, isTrue);
    expect(runs.single.text, 'www.example.com');
  });

  test('أرقام وعلامات عادية مش روابط', () {
    expect(splitLinks('رقمي 01000000000').single.isLink, isFalse);
    expect(splitLinks('السعر 12.5 جنيه').single.isLink, isFalse);
  });

  test('لينك في أول النص وآخر النص', () {
    expect(splitLinks('https://a.co').single.isLink, isTrue);
    final runs = splitLinks('https://a.co و https://b.co');
    expect(runs.map((r) => r.isLink).toList(), <bool>[true, false, true]);
  });

  test('displayText بيحط WORD JOINER بعد الـscheme عشان اللينك ما يتكسرش',
      () {
    final List<LinkRun> runs = splitLinks('شوف https://example.com/page وبعدين');
    final LinkRun link = runs.firstWhere((LinkRun r) => r.isLink);

    // اللي بيتفتح في المتصفح نضيف: مفيش أي حرف مخفي جواه.
    expect(link.text, 'https://example.com/page');
    expect(link.text.contains('\u2060'), isFalse);

    // اللي بيتعرض فيه WORD JOINER بعد `://` بس — مش في أي مكان تاني.
    expect(link.displayText, 'https://\u2060example.com/page');
    expect('\u2060'.allMatches(link.displayText).length, 1);
  });

  test('النص العادي مالوش WORD JOINER', () {
    final List<LinkRun> runs = splitLinks('كلام عادي');
    expect(runs.single.displayText, 'كلام عادي');
  });
}
