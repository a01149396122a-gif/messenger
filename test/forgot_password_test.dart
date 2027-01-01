import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/forgot_password_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// سيرفر الاسترجاع بيرجّع نجاح حتى لو الإيميل مش متسجل، فالنجاح مش دليل
/// إن الإيميل ده ليه حساب. الاختبار بيثبت إن الشيت مش بيقول إن الكود اتبعت
/// على الإيميل ده.
class _FakeResetAuth extends AuthService {
  final List<String> sentTo = <String>[];

  @override
  Future<void> sendPasswordResetCode(String email) async {
    sentTo.add(email);
  }
}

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

  testWidgets('الشيت مايأكدش إن الإيميل متسجل بعد إرسال الكود', (tester) async {
    final auth = _FakeResetAuth();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: ForgotPasswordSheet(auth: auth, initialEmail: 'ghost@example.com'),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ابعت الكود'));
    // pump عادي مش pumpAndSettle: بعد النجاح بيبدأ عدّاد إعادة الإرسال
    // (Timer.periodic ٦٠ ثانية) و pumpAndSettle بيستناه للأبد.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(auth.sentTo, <String>['ghost@example.com']);
    expect(find.textContaining('لو الإيميل ده متسجل'), findsOneWidget);
    expect(find.textContaining('ghost@example.com'), findsNothing);

    // إزالة الشيت بتلغي العدّاد، ومفيش timer معلّق بعد الاختبار.
    await tester.pumpWidget(const SizedBox());
  });
}
