// test-quality: منطق تنسيق بحت (نص) — مفيش واجهة ولا شبكة.
//
// عيب الفحص: عمود المدة في سجل المكالمات كان بيبان «···٢٢». الصفر العربي
// «٠» نقطة، فـ«٠٠:» تلات نقط متتالية والمستخدم مش بيفرّق بينهم. جرّبنا
// مسافة رقيقة («٠ :٢٢») لكن الـbidi قلب الترتيب لـ«٢٢:٠»، فالصيغة بقت
// «٢٢ث» لأقل من دقيقة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';

void main() {
  test('أقل من دقيقة: صيغة مختصرة «٢٢ث»', () {
    expect(Ar.callLogDuration(const Duration(seconds: 22)), '٢٢ث');
    expect(Ar.callLogDuration(const Duration(seconds: 59)), '٥٩ث');
  });

  test('ثانية واحدة', () {
    expect(Ar.callLogDuration(const Duration(seconds: 1)), '١ث');
  });

  test('فوق دقيقة: من غير مسافة زيادة', () {
    expect(Ar.callLogDuration(const Duration(seconds: 82)), '١:٢٢');
    expect(Ar.callLogDuration(const Duration(seconds: 754)), '١٢:٣٤');
  });

  test('ساعة وأكتر: نفس الشكل القديم', () {
    expect(Ar.callLogDuration(const Duration(seconds: 3722)), '٠١:٠٢:٠٢');
  });
}
