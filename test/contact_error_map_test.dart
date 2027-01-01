// عطل: إضافة اسم مش موجود في «جهات اتصال الخصوصية» كانت بتطلع «اتأكد من
// الاتصال وجرّب تاني» — يعني المستخدم المتصل يدوّر على مشكلة نت مش موجودة.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'package:messenger/features/settings/privacy_contacts_screen.dart';

void main() {
  test('اسم مش موجود: رسالة «مفيش مستخدم»، مش رسالة اتصال', () {
    final error = PostgrestException(
      message: 'JSON object requested, multiple (or no) rows returned',
      code: 'PGRST116',
    );
    expect(contactMutationMessage(error), 'مفيش مستخدم بالاسم ده.');
  });

  test('مهلة السيرفر ليها رسالتها لوحدها', () {
    expect(
      contactMutationMessage(TimeoutException('slow')),
      'السيرفر ماردش. جرّب تاني.',
    );
  });

  test('محظور: رسالة إذن، مش رسالة شبكة', () {
    final error = PostgrestException(
      message: 'permission denied for table privacy_contacts',
      code: '42501',
    );
    expect(contactMutationMessage(error), 'مش مسموح بالحساب ده.');
  });

  test('مضاف بالفعل', () {
    final error = PostgrestException(
      message: 'duplicate key value violates unique constraint',
      code: '23505',
    );
    expect(contactMutationMessage(error), 'الحساب ده مضاف بالفعل.');
  });

  test('خطأ شبكة حقيقي بيفضل رسالة الاتصال', () {
    expect(
      contactMutationMessage(Exception('socket closed')),
      contains('الاتصال'),
    );
  });
}
