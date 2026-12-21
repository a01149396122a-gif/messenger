import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/forgot_password_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> pumpSheet(WidgetTester tester, {String? email}) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: ForgotPasswordSheet(auth: AuthService(), initialEmail: email),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('شيت الاسترجاع بيبدأ بخطوة الإيميل', (tester) async {
    await pumpSheet(tester, email: 'a@b.com');
    expect(find.text('نسيت كلمة السر'), findsOneWidget);
    expect(find.text('ابعت الكود'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'الإيميل'), findsOneWidget);
  });

  testWidgets('إيميل غلط بيوقف قبل أي نداء للشبكة', (tester) async {
    await pumpSheet(tester);
    await tester.enterText(find.byType(TextField).first, 'not-an-email');
    await tester.tap(find.text('ابعت الكود'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب الإيميل اللي سجلت بيه'), findsOneWidget);
    expect(find.text('الكود'), findsNothing);
  });
}
