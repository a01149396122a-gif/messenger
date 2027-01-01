// عطل: صفحة الحالات كانت بتحوّل نص الاستثناء الخام (`'$error'`) وتخزنه،
// وتعرض «مش قادر أجيب الحالات» من غير سبب. وأي فشل تحديث (سحب للتحديث)
// كان بيمسح الحالات المعروضة من قدام المستخدم.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('صفحة الحالات بقت تستخدم AppFailure مش نص الاستثناء', () {
    final source =
        File('lib/features/status/status_page.dart').readAsStringSync();
    expect(source.contains(r"_error = '$error';"), isFalse,
        reason: 'نص الاستثناء الخام رجع للملف');
    expect(source.contains('AppFailure.from(error)'), isTrue);
    expect(source.contains('AppFailure.retryLabel'), isTrue);
  });

  test('الخطأ مابيمسحش بيانات معروضة', () {
    final source =
        File('lib/features/status/status_page.dart').readAsStringSync();
    // شرط العرض «مفيش حاجة معروضة»، وفشل التحديث الساكت بيتبلّغ بسناكبار.
    //
    // `_feed` مش nullable (بيبدأ `StatusFeed.empty()`)، فالمقارنة بـnull
    // كانت دايمًا false: لا شاشة خطأ ولا سبينر أول تحميل. الصح `isEmpty`.
    expect(source.contains('_error != null && _feed.isEmpty'), isTrue);
    expect(source.contains('_feed == null'), isFalse);
    expect(source.contains('final hadFeed = !_feed.isEmpty;'), isTrue);
    expect(source.contains('silent && hadFeed'), isTrue);
  });
}
