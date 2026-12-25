// عطل: شاشة المكالمات كانت بتقول «السجل محتاج نت» لأي فشل — حتى لو السبب
// صلاحيات أو خطأ سيرفر. المستخدم يدوّر على مشكلة شبكة مش موجودة.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('شاشة المكالمات بتعرض سبب الفشل الحقيقي', () {
    final source =
        File('lib/features/calls/call_history_screen.dart').readAsStringSync();
    // الرسالة الثابتة القديمة اتشالت.
    expect(source.contains('السجل محتاج نت'), isFalse);
    // والرسالة بقت من AppFailure.
    expect(source.contains('_failure!.message'), isTrue);
    expect(source.contains('AppFailure.retryLabel'), isTrue);
  });
}
