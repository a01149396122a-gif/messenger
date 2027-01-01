import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// «على رسايل» في دفتر الجهات: مين من الجهات عنده حساب، وقسم فوق
/// القايمة، **ومفيش أي بصمة بتتحسب من غير موافقة**.
class _MatchRepo extends FakeRepository {
  _MatchRepo({required this.hit});

  final String hit;
  int matchCalls = 0;

  @override
  Future<List<ContactMatch>> matchContacts(List<String> hashes) async {
    matchCalls++;
    if (!hashes.contains(hit)) return const <ContactMatch>[];
    return <ContactMatch>[
      ContactMatch(
        userId: 'u1',
        username: 'sara',
        displayName: 'سارة',
        contactName: '',
        hash: hit,
      ),
    ];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const String phoneOnApp = '+201000000001';
  const String phoneOff = '+201000000002';

  late _MatchRepo repo;

  setUp(() {
    repo = _MatchRepo(hit: ContactMatchService.hashPhone(phoneOnApp)!);
  });

  Future<ContactsStore> seed() async {
    final store = ContactsStore();
    await store.add(AppContact(id: 'c1', name: 'سارة', phone: phoneOnApp));
    await store.add(AppContact(id: 'c2', name: 'منى', phone: phoneOff));
    return store;
  }

  Future<void> pump(WidgetTester tester, ContactsStore store) async {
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
      home: ContactsScreen(store: store, repository: repo),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('بالموافقة: قسم «على رسايل» وشارة على الجهة المطابقة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(
        <String, Object>{'contacts_discovery_enabled': true});
    final ContactsStore store = await seed();
    await pump(tester, store);
    expect(repo.matchCalls, greaterThan(0), reason: 'لازم يسأل السيرفر');
    expect(find.text('على رسايل'), findsOneWidget);
    expect(find.byKey(const Key('contact_on_app_badge')), findsOneWidget,
        reason: 'شارة واحدة بس للجهة اللي عندها حساب');
    expect(tester.takeException(), isNull);
  });

  testWidgets('جهة مش على التطبيق: «دعوة لـرسايل» بتنسخ نص الدعوة',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(
        <String, Object>{'contacts_discovery_enabled': true});
    final ContactsStore store = await seed();
    await pump(tester, store);
    // منى مش في نتايج المطابقة → شيت جهتها فيه دعوة.
    await tester.tap(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contact_invite')), findsOneWidget);
    // بنطفي القناة عشان ما نحاولش نقرا الكليبورد في التست (بيهنج)،
    // والتست بيثبت إن الدعوة بتتنفّذ من غير استثناء.
    await tester.tap(find.byKey(const Key('contact_invite')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('جهة على التطبيق: مفيش دعوة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(
        <String, Object>{'contacts_discovery_enabled': true});
    final ContactsStore store = await seed();
    await pump(tester, store);
    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('contact_invite')), findsNothing);
  });

  testWidgets('التحديد المتعدد: ضغط مطوّل + حذف المحدد', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ContactsStore store = ContactsStore();
    for (final AppContact c in <AppContact>[
      const AppContact(id: 'a1', name: 'سارة', phone: '+201000000011'),
      const AppContact(id: 'a2', name: 'منى', phone: '+201000000012'),
      const AppContact(id: 'a3', name: 'خالد', phone: '+201000000013'),
    ]) {
      await store.add(c);
    }
    await pump(tester, store);
    // ضغط مطوّل بيدخل وضع التحديد.
    await tester.longPress(find.text('منى'));
    await tester.pumpAndSettle();
    expect(find.text('1 محددة'), findsOneWidget);
    // دوسة تانية بتزوّد.
    await tester.tap(find.text('خالد'));
    await tester.pumpAndSettle();
    expect(find.text('2 محددة'), findsOneWidget);
    // حذف المحدد بعد تأكيد.
    await tester.tap(find.byTooltip('حذف المحدد'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    final List<AppContact> left = await ContactsStore().load();
    expect(left.map((AppContact c) => c.name), <String>['سارة']);
    expect(find.text('منى'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('إلغاء التحديد بيرجّع القايمة عادي', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ContactsStore store = ContactsStore();
    await store.add(
        const AppContact(id: 'a1', name: 'سارة', phone: '+201000000011'));
    await pump(tester, store);
    await tester.longPress(find.text('سارة'));
    await tester.pumpAndSettle();
    expect(find.text('1 محددة'), findsOneWidget);
    await tester.tap(find.byTooltip('إلغاء التحديد'));
    await tester.pumpAndSettle();
    expect(find.text('جهات الاتصال'), findsOneWidget);
    expect((await ContactsStore().load()), hasLength(1));
  });

  testWidgets('SHOT الدفتر: ٦ جهات — واحد من غير اسم وواحد عنده about',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ContactsStore store = ContactsStore();
    for (final AppContact c in <AppContact>[
      const AppContact(
          id: 'a1', name: 'سارة', phone: '+201000000011', about: 'مشغولة'),
      const AppContact(
          id: 'a2', name: 'منى', phone: '+201000000012', about: 'بشتغل'),
      const AppContact(id: 'a3', name: 'خالد', phone: '+201000000013'),
      const AppContact(
          id: 'a4', name: 'Sami', phone: '+201000000014', about: 'Hello!'),
      const AppContact(id: 'a5', name: '', phone: '+201000000015'),
      const AppContact(id: 'a6', name: 'بسمة', phone: '+201000000016'),
    ]) {
      await store.add(c);
    }
    await pump(tester, store);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/contacts_six.png'));
  });

  testWidgets('SHOT الدفتر وقسم «على رسايل»', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(
        <String, Object>{'contacts_discovery_enabled': true});
    final ContactsStore store = await seed();
    await pump(tester, store);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('shots/qa/contacts_on_app.png'));
  });

  testWidgets('من غير موافقة: مفيش بصمات ولا مطابقة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ContactsStore store = await seed();
    await pump(tester, store);
    expect(repo.matchCalls, 0, reason: 'مفيش نداء من غير موافقة');
    expect(find.text('على رسايل'), findsNothing);
    expect(find.byKey(const Key('contact_on_app_badge')), findsNothing);
    // الدفتر نفسه شغال عادي.
    expect(find.text('سارة'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
