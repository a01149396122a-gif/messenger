@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
// استيراد التطبيق كله: بيتأكد إن كل الملفات اللي بتتبني على الويب فقط
// (MediaRecorder، XHR للتقدّم) بتتصرّف صح مع dart2js/DDC.
import 'package:messenger/main.dart' as app;

void main() {
  test('التطبيق بيتصرّف للويب من غير أخطاء', () {
    expect(app.main, isA<Function>());
  });
}
