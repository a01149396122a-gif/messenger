import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/browser_cache.dart' as browser_cache;

/// على الموبايل مفيش كاش متصفح: الدوال لازم ترجّع صفر وتعدّي من غير ما
/// ترمي — [MediaCache] بينداها في كل مرة بيحسب فيها الرقم اللي المستخدم
/// شايفه، وأي استثناء هنا كان هيخلي الرقم يفضل صفر أو الشاشة تفشل.
void main() {
  test('مفيش كاش متصفح بره المتصفح: صفر', () async {
    expect(await browser_cache.sizeBytes(), 0);
  });

  test('المسح على الموبايل ما بيرميش', () async {
    await browser_cache.clear();
    expect(await browser_cache.sizeBytes(), 0);
  });
}
