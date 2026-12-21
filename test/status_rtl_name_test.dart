import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_tokens.dart';

void main() {
  test('اتجاه الاسم بيتبع أول حرف قوي', () {
    expect(statusTextDirection('webtest2'), TextDirection.ltr);
    expect(statusTextDirection('عبدالله'), TextDirection.rtl);
    expect(statusTextDirection(''), TextDirection.rtl);
    expect(statusTextDirection('123'), TextDirection.rtl);
    expect(statusTextDirection('مستخدم webtest'), TextDirection.rtl);
  });
}
