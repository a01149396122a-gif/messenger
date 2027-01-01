import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/tab_title.dart';

/// عنوان التبويب على الويب: عدّاد الرسايل غير المقروءة.
void main() {
  test('من غير رسايل جديدة: اسم التطبيق لوحده', () {
    expect(tabTitleFor(0), 'Kokly');
  });

  test('العدد السالب بيتعامل زي صفر', () {
    expect(tabTitleFor(-3), 'Kokly');
  });

  test('العدد بيظهر بين قوسين', () {
    expect(tabTitleFor(1), 'Kokly (1)');
    expect(tabTitleFor(12), 'Kokly (12)');
  });

  test('اسم التطبيق بيتغيّر من غير ما الشكل يتغيّر', () {
    expect(tabTitleFor(3, appName: 'الرسائل'), 'الرسائل (3)');
    expect(tabTitleFor(0, appName: 'الرسائل'), 'الرسائل');
  });
}
