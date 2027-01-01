import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/contacts/contacts_screen.dart';
import 'package:messenger/features/contacts/contacts_store.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «حفظ» في «جهة اتصال جديدة» لازم تعمل حاجة: تحفظ، أو تقول الخطأ تحت
/// الحقل. قبل الإصلاح كان `if (e164 == null) return;` — الزرار ميّت وساكت.
///
/// flutter test test/contact_save_feedback_test.dart

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<ContactsStore> open(WidgetTester tester) async {
    final ContactsStore store = ContactsStore();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(ContactsScreen(store: store)));
    await tester.pumpAndSettle();
    return store;
  }

  Future<void> openNewContact(WidgetTester tester) async {
    await tester.tap(find.byTooltip('جهة اتصال جديدة').first);
    await tester.pumpAndSettle();
    expect(find.text('جهة اتصال جديدة'), findsOneWidget);
  }

  testWidgets('١: رقم غلط = رسالة تحت الحقل والديالوج بيفضل مفتوح',
      (WidgetTester tester) async {
    await open(tester);
    await openNewContact(tester);

    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), 'سارة');
    await tester.enterText(find.widgetWithText(TextField, 'الرقم'), 'abc');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('الرقم مش مظبوط'), findsOneWidget,
        reason: 'مفيش ضغطة بتعدي من غير رد');
    expect(find.text('جهة اتصال جديدة'), findsOneWidget,
        reason: 'الديالوج بيفضل مفتوح عشان اللي كتبه مايتلخبطش');
  });

  testWidgets('٢: اسم فاضي = رسالة تحت الحقل', (WidgetTester tester) async {
    await open(tester);
    await openNewContact(tester);

    await tester.enterText(find.widgetWithText(TextField, 'الرقم'), '01012345678');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.textContaining('اكتب اسم'), findsOneWidget);
    expect(find.text('جهة اتصال جديدة'), findsOneWidget);
  });

  testWidgets('٣: رقم صح = اتحفظ والديالوج قفل', (WidgetTester tester) async {
    final ContactsStore store = await open(tester);
    await openNewContact(tester);

    await tester.enterText(find.widgetWithText(TextField, 'الاسم'), 'سارة');
    await tester.enterText(
        find.widgetWithText(TextField, 'الرقم'), '01012345678');
    await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
    await tester.pumpAndSettle();

    expect(find.text('جهة اتصال جديدة'), findsNothing,
        reason: 'النجاح بيقفل الديالوج');
    final List<AppContact> saved = await store.load();
    expect(saved.length, 1);
    expect(saved.first.name, 'سارة');
    expect(saved.first.phone, startsWith('+20'));
  });
}
