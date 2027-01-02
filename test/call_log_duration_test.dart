// test-quality: منطق تنسيق بحت (نص) — مفيش واجهة ولا شبكة.
//
// عيب الفحص: عمود المدة في سجل المكالمات كان بيبان «···٢٢». الصفر العربي
// «٠» نقطة، فـ«٠٠:» تلات نقط متتالية والمستخدم مش بيفرّق بينهم.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';

void main() {
  test('أقل من دقيقة: مسافة رقيقة بين الصفر والنقطتين', () {
    expect(Ar.callLogDuration(const Duration(seconds: 22)), '٠\u2009:٢٢');
  });

  test('ثانية واحدة', () {
    expect(Ar.callLogDuration(const Duration(seconds: 1)), '٠\u2009:٠١');
  });

  test('فوق دقيقة: من غير مسافة زيادة', () {
    expect(Ar.callLogDuration(const Duration(seconds: 82)), '١:٢٢');
    expect(Ar.callLogDuration(const Duration(seconds: 754)), '١٢:٣٤');
  });

  test('ساعة وأكتر: نفس الشكل القديم', () {
    expect(Ar.callLogDuration(const Duration(seconds: 3722)), '٠١:٠٢:٠٢');
  });
}
