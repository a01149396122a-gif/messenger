// احتكاك في رحلة الدخول والتسجيل والإعدادات الحساسة: الحاجات اللي
// اتلقطت من اختبار حقيقي على نسخة الويب.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/invite_code_dialog.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

Widget app(Widget home) => MaterialApp(theme: AppTheme.dark(), home: home);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('نسيت كلمة السر مكانه تحت حقل الباسورد وبيعمل حاجة',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(SignInScreen(auth: AuthService())));
    await tester.pumpAndSettle();

    final link = find.text('نسيت كلمة السر؟');
    expect(link, findsOneWidget);
    // تحت حقل الباسورد، فوق زرار الدخول.
    final password = tester.getRect(find.byType(TextFormField).last);
    final login = tester.getRect(find.widgetWithText(FilledButton, 'دخول'));
    final rect = tester.getRect(link);
    expect(rect.top, greaterThan(password.bottom - 1));
    expect(rect.bottom, lessThan(login.top + 1));

    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('نسيت كلمة السر'), findsOneWidget);
  });

  testWidgets('التسجيل بيقول قواعد اسم المستخدم ويطلب تأكيد الباسورد',
      (tester) async {
    await tester.pumpWidget(app(SignInScreen(auth: AuthService())));
    await tester.pumpAndSettle();

    // الصفحة بقت أطول (كارت النموذج + شريط التاب)، فبنمرّر للزرار الأول.
    await tester.ensureVisible(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();

    // قواعد اسم المستخدم ظاهرة قبل ما يغلط، مش بعدها.
    expect(
      find.text('من ٣ لـ ٢٠ حرف: حروف إنجليزي صغيرة وأرقام و _ بس'),
      findsOneWidget,
    );
    expect(find.text('أكد كلمة السر'), findsOneWidget);
    expect(find.text('قواعد الاستخدام'), findsOneWidget);

    // باسوردين مختلفين: رسالة واضحة ومفيش تسجيل.
    // اسمك / اسم المستخدم / الإيميل / الباسورد / أكد الباسورد
    await tester.enterText(find.byType(TextFormField).at(0), 'عبدالله');
    await tester.enterText(find.byType(TextFormField).at(1), 'abdullah');
    await tester.enterText(find.byType(TextFormField).at(2), 'a@b.com');
    await tester.enterText(find.byType(TextFormField).at(3), 'secret1');
    await tester.enterText(find.byType(TextFormField).at(4), 'secret2');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('الكلمتين مش زي بعض'), findsOneWidget);

    // قواعد الاستخدام بتفتح وتتقفل.
    // الزرار بقى ثابت في آخر الشاشة مش بعد سطر الموافقة، فـensureVisible
    // على الزرار مابيوصلش للسطر؛ لازم نسكرول للسطر نفسه الأول.
    await tester.ensureVisible(find.text('قواعد الاستخدام'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('قواعد الاستخدام'));
    await tester.pumpAndSettle();
    expect(
      find.text('رقم موبايلك مش مطلوب. لو ربطته، بيتحوّل لبصمة على جهازك — '
          'الرقم نفسه مش بيتبعت ولا بيتخزن في أي مكان.'),
      findsOneWidget,
    );
  });

  testWidgets('تبديل الدخول/التسجيل بيصفّر رسايل الخطأ القديمة', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app(SignInScreen(auth: AuthService())));
    await tester.pumpAndSettle();

    // الصفحة بقت أطول (كارت النموذج + شريط التاب)، فبنمرّر للزرار الأول.
    await tester.ensureVisible(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(2), 'abc');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('الإيميل مش صحيح'), findsOneWidget);

    // رجوع للدخول: الخطأ بتاع التسجيل مايفضلش معلّق تحت حقل تاني.
    await tester.ensureVisible(find.text('عندي حساب بالفعل — دخول'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('عندي حساب بالفعل — دخول'));
    await tester.pumpAndSettle();
    expect(find.text('الإيميل مش صحيح'), findsNothing);
    expect(find.text('اكتب اسمك'), findsNothing);
    expect(find.text('اختار اسم مستخدم'), findsNothing);
  });

  testWidgets('حقل الإيميل بيشيل المسافات وبيملأ نفسه', (tester) async {
    await tester.pumpWidget(app(SignInScreen(auth: AuthService())));
    await tester.pumpAndSettle();

    final email = find.byType(TextFormField).first;
    await tester.enterText(email, ' a@b.com ');
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(email).controller?.text, 'a@b.com');
    // الإعدادات بتروح للـEditableText جوه الحقل.
    final editable = tester.widget<EditableText>(
      find.descendant(of: email, matching: find.byType(EditableText)),
    );
    expect(editable.autofillHints, contains(AutofillHints.email));
  });

  testWidgets('كود الدعوة بيقول إنه مرة واحدة على الحساب', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(Scaffold(
      body: InviteCodePrompt(repository: repo, onDone: (_) {}),
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('مرة واحدة'), findsOneWidget);
  });

  testWidgets('الخصوصية بتعرّف «الكل» وبتحط «تم» في شيت الاختيار',
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(
        app(PrivacySettingsScreen(repository: repo)));
    await tester.pumpAndSettle();

    expect(find.textContaining('«الكل» معناه أي حد في التطبيق'), findsOneWidget);

    await tester.tap(find.text('آخر ظهور'));
    await tester.pumpAndSettle();
    expect(find.text('تم'), findsOneWidget);
    await tester.ensureVisible(find.text('تم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تم'));
    await tester.pumpAndSettle();
    expect(find.text('تم'), findsNothing);
  });

  testWidgets('شاشة الحساب بتقول عواقب حذف الحساب', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(app(AccountSettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: repo.me,
      initialName: 'عبدالله',
    )));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('حذف حسابي'), 200);
    await tester.pumpAndSettle();
    expect(find.textContaining('بيمسح حسابك وبياناته نهائيًا'), findsOneWidget);
  });
}
