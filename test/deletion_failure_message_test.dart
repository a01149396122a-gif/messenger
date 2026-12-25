// عطل: «حذف عندي» كان بيرجع الرسالة بصمت بعد ~٦ ثواني ومعاها «حصل خطأ
// غير متوقع» — من غير أي سبب، ولو السبب إن الدالة مش موجودة على السيرفر
// المستخدم يفضل يدوس تاني للأبد.
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:messenger/core/errors/app_failure.dart';

void main() {
  test('دالة ناقصة على السيرفر: رسالة مختلفة مش «جرّب تاني»', () {
    final message = deletionFailureMessage(
      PostgrestException(message: 'Could not find the function', code: 'PGRST202'),
      what: 'الحذف عندي',
    );
    expect(message, contains('مش متاح على السيرفر'));
    expect(message, isNot(contains('جرّب تاني')));
  });

  test('42883 (الدالة مش في Postgres) نفس الحالة', () {
    expect(
      deletionFailureMessage(
        PostgrestException(message: 'function does not exist', code: '42883'),
        what: 'الحذف عندي',
      ),
      contains('مش متاح على السيرفر'),
    );
  });

  test('فشل عابر: السبب الحقيقي من AppFailure', () {
    expect(
      deletionFailureMessage(
        PostgrestException(message: 'permission denied', code: '42501'),
        what: 'الحذف عندي',
      ),
      contains('مش مسموح'),
    );
    expect(
      deletionFailureMessage(Exception('boom'), what: 'الحذف عندي'),
      contains('الحذف عندي فشل'),
    );
  });
}
