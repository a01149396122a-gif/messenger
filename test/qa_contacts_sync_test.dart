import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// مزامنة دفتر التطبيق مع دفتر الجهاز: الإضافة والتحديث والتعليم — من
/// غير ما نحذف حاجة المستخدم كتبها.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<ContactsStore> storeWith(List<AppContact> list) async {
    final ContactsStore store = ContactsStore();
    for (final AppContact c in list) {
      await store.add(c);
    }
    return store;
  }

  test('رقم جديد في الجهاز بيتضاف كجهة منفصلة', () async {
    final ContactsStore store =
        await storeWith(<AppContact>[
      const AppContact(id: 'a', name: 'سارة', phone: '+201000000001'),
    ]);
    final ContactsSyncReport report = await store.syncFromDevice(
      <({String name, String phone})>[
        (name: 'سارة', phone: '+201000000001'),
        (name: 'منى', phone: '+201000000002'),
      ],
    );
    expect(report.added, 1);
    final List<AppContact> list = await store.load();
    expect(list.map((AppContact c) => c.phone), contains('+201000000002'));
    expect(list, hasLength(2));
  });

  test('الاسم بيتحدّث من الجهاز', () async {
    final ContactsStore store = await storeWith(<AppContact>[
      const AppContact(id: 'a', name: 'سارة', phone: '+201000000001'),
    ]);
    final ContactsSyncReport report = await store.syncFromDevice(
      <({String name, String phone})>[
        (name: 'سارة أحمد', phone: '+201000000001'),
      ],
    );
    expect(report.renamed, 1);
    expect((await store.load()).single.name, 'سارة أحمد');
  });

  test('الحذف من الجهاز ما بيحذفش الجهة — بيعلّمها بس', () async {
    final ContactsStore store = await storeWith(<AppContact>[
      const AppContact(id: 'a', name: 'سارة', phone: '+201000000001'),
      const AppContact(id: 'b', name: 'منى', phone: '+201000000002'),
    ]);
    final ContactsSyncReport report = await store.syncFromDevice(
      <({String name, String phone})>[
        (name: 'سارة', phone: '+201000000001'),
      ],
    );
    expect(report.missingOnDevice, 1);
    final List<AppContact> list = await store.load();
    expect(list, hasLength(2), reason: 'مفيش حذف');
    final AppContact mona =
        list.firstWhere((AppContact c) => c.phone == '+201000000002');
    expect(mona.onDevice, isFalse);
  });

  test('الجهة اللي رجعت للجهاز بتتعلّم موجودة تاني', () async {
    final ContactsStore store = await storeWith(<AppContact>[
      const AppContact(
          id: 'a', name: 'سارة', phone: '+201000000001', onDevice: false),
    ]);
    final ContactsSyncReport report = await store.syncFromDevice(
      <({String name, String phone})>[
        (name: 'سارة', phone: '+201000000001'),
      ],
    );
    expect(report.restored, 1);
    expect((await store.load()).single.onDevice, isTrue);
  });

  test('مفتاح المزامنة مقفول افتراضيًا وبيتحفظ', () async {
    final ContactsStore store = ContactsStore();
    expect(await store.syncEnabled(), isFalse);
    await store.setSyncEnabled(true);
    expect(await store.syncEnabled(), isTrue);
    await store.setSyncEnabled(false);
    expect(await store.syncEnabled(), isFalse);
  });

  // TODO(غير مغطّى): مزامنة الشاشة التلقائية (المفتاح + الموافقة + قراءة
  // الجهاز) مش عليها تست لسه — أول محاولة علّقت في الهارنس (نداءات
  // متسلسلة: load → sync → load). المنطق نفسه (الدمج والتعليم والاسم)
  // مغطّى بالكامل في التستات اللي تحت.

  test('الجهة القديمة اللي اتكتبت قبل المزامنة بتعتبر موجودة', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'contacts.book.v1':
          '[{"id":"old","name":"قديمة","phone":"+201000000009"}]',
    });
    final ContactsStore store = ContactsStore();
    expect((await store.load()).single.onDevice, isTrue);
  });
}
