import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// «الكلمتين مش زي بعض» كانت بتفضل ظاهرة بعد ما المستخدم يصلّح الحقل الأول:
/// الفاليديشن بيشتغل على الحقل اللي اتغيّر بس، وحقل التأكيد ما بيتفحصش تاني.
class _FakeAuth extends AuthService {
  @override
  User? get currentUser => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('خطأ التأكيد بيختفي أول ما الكلمتين يتطابقوا',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SignInScreen(auth: _FakeAuth()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء حساب').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة السر'),
        'secret123');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'أكد كلمة السر'), 'different');
    await tester.pumpAndSettle();

    // محاولة إرسال = تشغيل الفاليديشن التلقائي.
    await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
    await tester.pumpAndSettle();
    expect(find.text('الكلمتين مش زي بعض'), findsOneWidget);

    // المستخدم صلّح الحقل الأول — الخطأ لازم يختفي من غير ما يلمس التأكيد.
    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة السر'),
        'different');
    await tester.pumpAndSettle();
    expect(find.text('الكلمتين مش زي بعض'), findsNothing,
        reason: 'الخطأ القديم بيفضل معلّق لو الفاليديشن ما اشتغلش على الحقلين');
  });
}
