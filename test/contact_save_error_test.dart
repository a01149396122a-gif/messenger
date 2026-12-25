// عطل: لو حفظ جهة الاتصال فشل لأي سبب (تخزين/مساحة/صلاحية) الرسالة كانت
// بتقول «الرقم ده موجود في الدفتر» — المستخدم يدوّر على رقم مكرر مش موجود.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('التكرار وفشل الحفظ ليهم رسالتين مختلفتين', () {
    final source =
        File('lib/features/contacts/contacts_screen.dart').readAsStringSync();
    expect(source.contains('الرقم ده موجود في الدفتر'), isTrue);
    expect(source.contains('مش قادر أحفظ — جرّب تاني'), isTrue);
    // الرسالة بتتفرّع على وجود استثناء مش على `ok` لوحده.
    expect(source.contains('failure != null'), isTrue);
  });

  test('مخزن الجهات بيرجّع false للتكرار بس', () {
    final source =
        File('lib/features/contacts/contacts_store.dart').readAsStringSync();
    // العقد اللي الرسالتين مبنيتين عليه.
    expect(
      source.contains(
          'if (list.any((AppContact c) => c.phone == contact.phone)) return false;'),
      isTrue,
    );
  });
}
