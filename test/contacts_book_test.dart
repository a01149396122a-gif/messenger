import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// دفتر جهات التطبيق: قايمة/بحث/إضافة/حذف + استيراد بحل التكرار.
Future<void> _pump(
  WidgetTester tester, {
  ContactsStore? store,
  Future<DeviceContactsResult> Function()? device,
}) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ContactsScreen(store: store, device: device),
  ));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('إضافة/بحث/حذف في المخزن', (WidgetTester tester) async {
    final store = ContactsStore();
    expect(await store.add(const AppContact(
        id: 'a', name: 'سارة', phone: '+201000000001')), isTrue);
    expect(await store.add(const AppContact(
        id: 'b', name: 'منى', phone: '+201000000002')), isTrue);
    // نفس الرقم: مرفوض.
    expect(await store.add(const AppContact(
        id: 'c', name: 'سارة تاني', phone: '+201000000001')), isFalse);
    expect((await store.search('سا')).single.name, 'سارة');
    expect((await store.search('000000002')).single.name, 'منى');
    await store.remove('a');
    expect(await store.load(), hasLength(1));
  });

  testWidgets('استيراد من الجهاز بيحل التكرار', (WidgetTester tester) async {
    final store = ContactsStore();
    await store.add(const AppContact(
        id: 'a', name: 'سارة', phone: '+201000000001'));
    final result = await store.importFromDevice(<({String name, String phone})>[
      (name: 'سارة', phone: '+201000000001'),
      (name: 'خالد', phone: '+201000000003'),
      (name: 'خالد تاني', phone: '+201000000003'),
    ]);
    expect(result.added, 1, reason: 'خالد مرة واحدة بس');
    expect(result.duplicates, 2, reason: 'سارة موجودة + تكرار خالد');
    expect((await store.load()).length, 2);
  });

  testWidgets('الدفتر فاضي: رسالة واضحة', (WidgetTester tester) async {
    await _pump(tester, store: ContactsStore());
    expect(find.text('الدفتر فاضي'), findsOneWidget);
  });

  testWidgets('القايمة والبحث', (WidgetTester tester) async {
    final store = ContactsStore();
    await store.add(const AppContact(
        id: 'a', name: 'سارة', phone: '+201000000001'));
    await store.add(const AppContact(
        id: 'b', name: 'منى', phone: '+201000000002'));
    await _pump(tester, store: store);
    expect(find.text('سارة'), findsOneWidget);
    expect(find.text('منى'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'منى');
    await tester.pumpAndSettle();
    final Finder inList = find.descendant(
        of: find.byType(ListView), matching: find.text('منى'));
    expect(inList, findsOneWidget);
    expect(find.text('سارة'), findsNothing);
  });

  testWidgets('استيراد من الجهاز من الشاشة', (WidgetTester tester) async {
    final store = ContactsStore();
    await _pump(
      tester,
      store: store,
      device: () async => const DeviceContactsResult(
        contacts: <DeviceContact>[
          DeviceContact(name: 'خالد', phone: '+201000000003'),
        ],
        denied: false,
      ),
    );
    await tester.tap(find.byTooltip('استيراد من دفتر الجهاز'));
    await tester.pumpAndSettle();
    expect(find.text('خالد'), findsOneWidget);
    expect((await store.load()).single.phone, '+201000000003');
  });

  testWidgets('الدايلر بيقترح من الدفتر وقت الكتابة', (WidgetTester tester) async {
    final store = ContactsStore();
    await store.add(const AppContact(
        id: 'a', name: 'سارة', phone: '+201000000001'));
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: CallDialerScreen(contacts: store),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('0'));
    await tester.tap(find.text('1'));
    await tester.pumpAndSettle();
    // الاقتراح ظاهر بالاسم، والضغط عليه بيحط الرقم كامل.
    expect(find.text('سارة'), findsOneWidget);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(find.byKey(const Key('dialpad-display'))).data,
      '+201000000001',
    );
  });
}
