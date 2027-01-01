// test-quality: يقارن النص المعروض باللينك الأصلي (فواصل/بايتات صفرية) — دالة تنسيق نص بحتة.
// لينك طويل في فقاعة ضيقة كان بيتكسر بعد `https://` بالظبط، فيبقى
// `https://` في سطر والباقي في السطر اللي بعده.
//
// الحل: فواصل صفرية العرض عند `/` و`.` جوه المسار (مش جوه الـscheme).
// الاختبار بيقيس الكسر الحقيقي من الـTextPainter، مش بيدور على نص.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/link_text.dart';

const String _sentence =
    'شوف اللينك ده https://example.com/page وبعدين قولي رأيك.';

/// أقصى إزاحة في السطر اللي فيه [offset].
TextRange _lineOf(TextPainter painter, int offset) =>
    painter.getLineBoundary(TextPosition(offset: offset));

TextPainter _layout(String text, {required double width}) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 14)),
    textDirection: TextDirection.rtl,
  )..layout(maxWidth: width);
  return painter;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // المحارف غير المرئية اللي بتتحكم في اللف: فاصل صفري (بيسمح بالكسر)
  // وword joiner (بيمنع الكسر).
  String visible(String text) =>
      text.replaceAll(RegExp('[\u200B\u2060]'), '');

  test('النص المعروض بيساوي اللينك الأصلي من غير الفواصل', () {
    const String link = 'https://example.com/page';
    expect(visible(breakableLinkText(link)), link);
  });

  test('مفيش فاصل صفري جوه الـscheme', () {
    final String out = breakableLinkText('https://example.com/page');
    int seen = 0;
    int zeroWidth = 0;
    for (final String ch in out.split('')) {
      if (ch == '\u200B') {
        zeroWidth++;
        continue;
      }
      seen++;
      if (seen == 'https://'.length) break;
    }
    expect(zeroWidth, 0, reason: 'فاصل صفري جوه https:// — الكسر هيرجع');
  });

  test('الكسر مش بيحصل بعد https:// في فقاعة ضيقة', () {
    final List<LinkRun> runs = splitLinks(_sentence);
    final StringBuffer shown = StringBuffer();
    int schemeOffset = -1;
    for (final LinkRun run in runs) {
      if (run.isLink) {
        schemeOffset = shown.length;
        shown.write(breakableLinkText(run.text));
      } else {
        shown.write(run.text);
      }
    }
    expect(schemeOffset, greaterThan(0));

    // عرض ١٦٠dp: أضيق من إن اللينك كله ياخد سطر.
    final TextPainter painter = _layout(shown.toString(), width: 160);
    // آخر حرف في الـscheme هو الـ`/` التاني.
    final int lastSchemeChar = schemeOffset + 'https://'.length - 1;
    final TextRange line = _lineOf(painter, lastSchemeChar);
    expect(line.end, greaterThan(lastSchemeChar + 1),
        reason: 'السطر بيخلص عند https:// — اللينك بيتكسر بعد الـscheme');
  });
}
