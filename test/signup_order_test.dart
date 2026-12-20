import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('ترتيب حقول إنشاء الحساب: إيميل، باسورد، اسم، اسم مستخدم',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: SignInScreen(auth: AuthService()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('معنديش حساب — أعمل واحد'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    expect(fields, findsNWidgets(4));
    double top(int index) => tester.getTopLeft(fields.at(index)).dy;

    // 0 = الإيميل، 1 = الباسورد، 2 = الاسم، 3 = اسم المستخدم
    expect(top(0), lessThan(top(1)));
    expect(top(1), lessThan(top(2)));
    expect(top(2), lessThan(top(3)));
  });
}
