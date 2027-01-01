import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// عطل: لو حفظ جهة الاتصال فشل لأي سبب (تخزين/مساحة/صلاحية) الرسالة كانت
/// بتقول «الرقم ده موجود في الدفتر» — المستخدم يدوّر على رقم مكرر مش موجود.
///
/// التأكيد القديم كان بيقرا **مصدر** `contacts_screen.dart` ويدوّر على
/// النصين وعلى التوكن `failure != null`. لو الرسالتين اتبدلوا (يعني الفشل
/// الحقيقي بقى بيقول «الرقم موجود» تاني — نفس العيب الأصلي) النصين لسه في
/// الملف والتست يفضل أخضر. هنا بنفتح الديالوج ونقرا الرسالة اللي المستخدم
/// بيشوفها فعلاً، في الحالتين.
class _FailingStore extends ContactsStore {
  @override
  Future<bool> add(AppContact contact) async =>
      throw StateError('disk full');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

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
      home: ContactsScreen(store: store),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('جهة اتصال جديدة').first);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, String name, String phone) async {
    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), name);
    await tester.enterText(find.widgetWithText(TextField, 'الرقم'), phone);
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('فشل تخزين = «مش قادر أحفظ»، مش «الرقم موجود»',
      (WidgetTester tester) async {
    await pump(tester, _FailingStore());
    await fill(tester, 'سارة', '01012345678');

    expect(find.text('مش قادر أحفظ — جرّب تاني'), findsOneWidget,
        reason: 'فشل التخزين ليه رسالته');
    expect(find.text('الرقم ده موجود في الدفتر'), findsNothing,
        reason: 'الفشل مش تكرار — مفيش رقم مكرر يدوّر عليه المستخدم');
    expect(find.text('جهة اتصال جديدة'), findsOneWidget,
        reason: 'الديالوج بيفضل مفتوح واللي اتكتب مايضيعش');
  });

  testWidgets('رقم مكرر = «الرقم موجود في الدفتر»', (WidgetTester tester) async {
    final ContactsStore store = ContactsStore();
    await store.add(const AppContact(
        id: 'c-1', name: 'سارة', phone: '+201012345678'));
    await pump(tester, store);
    await fill(tester, 'سارة تاني', '01012345678');

    expect(find.text('الرقم ده موجود في الدفتر'), findsOneWidget);
    expect(find.text('مش قادر أحفظ — جرّب تاني'), findsNothing,
        reason: 'التكرار مش فشل تخزين');
  });

  test('المخزن بيرجّع false للتكرار بس، وبيرجّع true للجديد',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ContactsStore store = ContactsStore();
    const AppContact one =
        AppContact(id: 'c-1', name: 'سارة', phone: '+201012345678');
    expect(await store.add(one), isTrue, reason: 'أول مرة: اتحفظت');
    expect(await store.add(one), isFalse, reason: 'تاني مرة: تكرار');
    expect((await store.load()).length, 1,
        reason: 'التكرار مايتضاعفش في الدفتر');
  });
}
