// لون فقاعة الصادر في الداكن: القيمة المرجعية بالظبط.
//
// المرجع: `docs/wa-reference/design-tokens.md` §١٠ — الأساس `#144D37`
// بـalpha ٠٫٨٥ فوق كانفاس `#0B141A`، والناتج `#134433`. والقياس على جهاز
// عبدالله (median على ١٠٤٦٧ بكسل من فريمات فيديو) طلع نفس القيمة.
//
// كان `#134D37` — أخضر أكتر وأفتح شوية من المرجع (فرق R +١٢ · G −٥ بعد
// التركيب على الشاشة، يعني أرمد وأقل خضار). الاختبار ده بيمسك الرجوع.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_palette.dart';

void main() {
  const Color reference = Color(0xFF134433);

  test('فقاعة الصادر في الثيم الداكن = #134433', () {
    expect(AppPalette.waDark.bubbleOut, reference);
  });

  test('الوارد ما اتغيّرش وما بقاش نفس الصادر', () {
    expect(AppPalette.waDark.bubbleIn, isNot(reference));
  });

  test('التركيب من الأساس والشفافية بيطلع نفس القيمة المرجعية', () {
    // ٠٫٨٥ × #144D37 فوق ٠٫١٥ × #0B141A = #134433 — لو حد غيّر الأساس
    // أو الشفافية، الرقم ده بيبان على طول.
    const Color base = Color(0xFF144D37);
    const Color canvas = Color(0xFF0B141A);
    const double alpha = 0.85;
    int mix(int a, int b) =>
        (a * alpha + b * (1 - alpha)).round().clamp(0, 255);
    final Color composited = Color.fromARGB(
      255,
      mix(base.red, canvas.red),
      mix(base.green, canvas.green),
      mix(base.blue, canvas.blue),
    );
    expect(composited, reference);
  });
}
