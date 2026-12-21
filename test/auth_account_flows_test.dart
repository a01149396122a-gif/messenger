import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/forgot_password_sheet.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// نسخة من AuthService من غير أي شبكة: كل نداء بيتسجل، والاختبار بيحدد
/// بيرمي إيه. الشاشات الحقيقية هي اللي بتتختبر، مش نسخة منها.
class FakeAuth extends AuthService {
  Object? sendCodeError;
  Object? verifyError;
  Object? updateError;
  Object? signInError;
  Object? signUpError;
  Object? resendError;
  Object? deleteError;
  bool? usernameFree = true;
  AuthResponse? signUpResult;
  User? currentUserOverride;
  String? signedInEmail;

  int sendCodeCalls = 0;
  int resendCalls = 0;
  int signInCalls = 0;
  int signOutCalls = 0;
  int deleteCalls = 0;
  final List<String> codesSentTo = <String>[];

  @override
  User? get currentUser => currentUserOverride;

  @override
  Future<void> sendPasswordResetCode(String email) async {
    sendCodeCalls++;
    codesSentTo.add(email);
    if (sendCodeError != null) throw sendCodeError!;
  }

  @override
  Future<void> resendConfirmation(String email) async {
    resendCalls++;
    codesSentTo.add(email);
    if (resendError != null) throw resendError!;
  }

  @override
  Future<AuthResponse> verifyPasswordResetCode({
    required String email,
    required String code,
  }) async {
    if (verifyError != null) throw verifyError!;
    return AuthResponse(user: currentUserOverride);
  }

  @override
  Future<void> updatePassword(String password) async {
    if (updateError != null) throw updateError!;
  }

  @override
  Future<bool?> usernameAvailable(String username) async => usernameFree;

  @override
  Future<AuthResponse> signUp(
    String email,
    String password,
    String displayName,
    String username,
  ) async {
    if (signUpError != null) throw signUpError!;
    return signUpResult ?? AuthResponse();
  }

  @override
  Future<AuthResponse> signIn(String email, String password) async {
    signInCalls++;
    signedInEmail = email;
    if (signInError != null) throw signInError!;
    return AuthResponse(user: currentUserOverride);
  }

  @override
  Future<void> deleteAccount() async {
    deleteCalls++;
    if (deleteError != null) throw deleteError!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
  }
}

User testUser({String id = 'u1', String email = 'a@b.com'}) => User(
      id: id,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      email: email,
      createdAt: DateTime.utc(2026, 1, 1).toIso8601String(),
      identities: const <UserIdentity>[],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Widget host(Widget child) =>
      MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: child));

  Widget signInApp(AuthService auth, {String? notice}) => MaterialApp(
        theme: AppTheme.dark(),
        home: SignInScreen(auth: auth, notice: notice),
      );

  group('رسايل الأخطاء بالعربي', () {
    test('كود الاسترجاع الغلط أو المنتهي بيتقال بالعربي مش بالإنجليزي',
        () {
      final message = AuthService.arabicError(
        AuthException('Token has expired or is invalid'),
      );
      expect(message, 'الكود غلط أو انتهت مدته. اطلب كود جديد وجرّب تاني.');
      expect(message.contains('Token'), isFalse);
    });

    test('حد إرسال الإيميل ليه رسالة مفهومة', () {
      expect(
        AuthService.arabicError(
          AuthException('email rate limit exceeded'),
        ),
        'بعتنا رسايل كتير على الإيميل ده. استنى شوية وجرّب تاني.',
      );
    });

    test('فشل إنشاء الحساب من السيرفر بيقول للمستخدم يعمل إيه', () {
      final message = AuthService.arabicError(
        AuthException('Database error saving new user'),
      );
      expect(message.contains('اسم المستخدم'), isTrue);
      expect(message.contains('Database'), isFalse);
    });

    test('جلسة اختفت وسط العملية بتقول ادخل تاني', () {
      expect(
        AuthService.arabicError(AuthException('Auth session missing!')),
        'الجلسة خلصت — ادخل تاني وجرّب.',
      );
    });

    test('بيانات الدخول الغلط زي ما هي', () {
      expect(
        AuthService.arabicError(
          AuthException('Invalid login credentials'),
        ),
        'الإيميل أو الباسورد غلط.',
      );
    });
  });

  group('استرجاع كلمة السر بالكود', () {
    testWidgets('بعد إرسال الكود بتظهر خطوة الكود والباسورد الجديد',
        (tester) async {
      final auth = FakeAuth();
      await tester.pumpWidget(host(
        ForgotPasswordSheet(auth: auth, initialEmail: 'a@b.com'),
      ));
      await tester.tap(find.text('ابعت الكود'));
      await tester.pumpAndSettle();

      expect(auth.sendCodeCalls, 1);
      expect(auth.codesSentTo.single, 'a@b.com');
      expect(find.text('غيّر الباسورد'), findsOneWidget);
    });

    testWidgets('الكود الغلط بيفضل في نفس الخطوة وبرسالة عربية', (tester) async {
      final auth = FakeAuth()
        ..verifyError = AuthException('Token has expired or is invalid');
      await tester.pumpWidget(host(
        ForgotPasswordSheet(auth: auth, initialEmail: 'a@b.com'),
      ));
      await tester.tap(find.text('ابعت الكود'));
      await tester.pumpAndSettle();

      await tester.enterText(find.widgetWithText(TextField, 'الكود'), '123456');
      await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد الجديد'),
        'newpass1',
      );
      await tester.tap(find.text('غيّر الباسورد'));
      await tester.pumpAndSettle();

      expect(
        find.text('الكود غلط أو انتهت مدته. اطلب كود جديد وجرّب تاني.'),
        findsOneWidget,
      );
      // لسه في خطوة الكود — مش رجع لخطوة الإيميل ولا قال إنه نجح
      expect(find.text('غيّر الباسورد'), findsOneWidget);
      expect(find.text('تمام'), findsNothing);
    });

    testWidgets('زرار «ابعت تاني» مقفول بمهلة، وبعدها بيبعت فعلًا',
        (tester) async {
      final auth = FakeAuth();
      await tester.pumpWidget(host(
        ForgotPasswordSheet(auth: auth, initialEmail: 'a@b.com'),
      ));
      await tester.tap(find.text('ابعت الكود'));
      // مش pumpAndSettle: عدّاد الإرسال بيجدّد نفسه كل ثانية، والـsettle
      // بيمشي بالوقت لحد ما يخلص.
      await tester.pump();
      await tester.pump();

      final waiting = find.text('ابعت تاني بعد 60 ثانية');
      expect(waiting, findsOneWidget);
      final waitingButton = tester.widget<TextButton>(
        find.ancestor(of: waiting, matching: find.byType(TextButton)),
      );
      expect(waitingButton.onPressed, isNull);

      await tester.pump(const Duration(seconds: 60));

      final ready = find.text('ماجاتليش — ابعت تاني');
      expect(ready, findsOneWidget);
      await tester.tap(ready);
      await tester.pump();
      await tester.pump();

      expect(auth.sendCodeCalls, 2);
      expect(find.text('بعتنا كود جديد على a@b.com.'), findsOneWidget);
    });

    testWidgets('بعد النجاح الرسالة بتقول إنه داخل فعلًا', (tester) async {
      final auth = FakeAuth()..currentUserOverride = testUser();
      await tester.pumpWidget(host(
        ForgotPasswordSheet(auth: auth, initialEmail: 'a@b.com'),
      ));
      await tester.tap(find.text('ابعت الكود'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'الكود'), '123456');
      await tester.enterText(
        find.widgetWithText(TextField, 'الباسورد الجديد'),
        'newpass1',
      );
      await tester.tap(find.text('غيّر الباسورد'));
      await tester.pumpAndSettle();

      expect(find.text('اتغيرت، وانت داخل على حسابك دلوقتي.'), findsOneWidget);
    });

    testWidgets('حد الإرسال بيظهر بالعربي في خطوة الكود', (tester) async {
      final auth = FakeAuth()
        ..sendCodeError = AuthException('email rate limit exceeded');
      await tester.pumpWidget(host(
        ForgotPasswordSheet(auth: auth, initialEmail: 'a@b.com'),
      ));
      await tester.tap(find.text('ابعت الكود'));
      await tester.pumpAndSettle();

      expect(
        find.text('بعتنا رسايل كتير على الإيميل ده. استنى شوية وجرّب تاني.'),
        findsOneWidget,
      );
      expect(find.text('غيّر الباسورد'), findsNothing);
    });
  });

  group('تسجيل حساب جديد', () {
    Future<void> openSignUp(WidgetTester tester, FakeAuth auth) async {
      await tester.pumpWidget(signInApp(auth));
      await tester.pumpAndSettle();
      await tester.tap(find.text('معنديش حساب — أعمل واحد'));
      await tester.pumpAndSettle();
    }

    testWidgets('إيميل متسجل قبل كده بيترفض بوضوح مش بيعدي كنجاح',
        (tester) async {
      // Supabase بيرجّع مستخدم من غير هويات لما الإيميل موجود — يعني
      // من غير الفحص ده الشاشة كانت بتقول "اتعمل الحساب".
      final auth = FakeAuth()
        ..signUpResult = AuthResponse(user: testUser());
      await openSignUp(tester, auth);

      await tester.enterText(find.byType(TextFormField).at(0), 'عبدالله');
      await tester.enterText(find.byType(TextFormField).at(1), 'abdullah');
      await tester.enterText(find.byType(TextFormField).at(2), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(3), 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'الإيميل ده متسجل قبل كده. ادخل بيه، أو استرجع كلمة السر لو نسيتها.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('اتعمل الحساب'), findsNothing);
      // رجع لوضع الدخول عشان يكمل على حسابه القديم
      expect(find.widgetWithText(FilledButton, 'دخول'), findsOneWidget);
    });

    testWidgets('اسم مستخدم محجوز بيوقف قبل أي تسجيل', (tester) async {
      final auth = FakeAuth()..usernameFree = false;
      await openSignUp(tester, auth);

      await tester.enterText(find.byType(TextFormField).at(0), 'عبدالله');
      await tester.enterText(find.byType(TextFormField).at(1), 'abdullah');
      await tester.enterText(find.byType(TextFormField).at(2), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(3), 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, 'إنشاء حساب'));
      await tester.pumpAndSettle();

      expect(find.text('الاسم ده محجوز، اختار غيره.'), findsOneWidget);
      expect(auth.signInCalls, 0);
    });
  });

  group('تسجيل الدخول', () {
    testWidgets('إيميل مش متأكد: بيظهر طريق يبعت التأكيد تاني',
        (tester) async {
      final auth = FakeAuth()..signInError = AuthException('Email not confirmed');
      await tester.pumpWidget(signInApp(auth));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, 'دخول'));
      await tester.pumpAndSettle();

      expect(
        find.text('لازم تأكد الإيميل من اللينك اللي اتبعتلك.'),
        findsOneWidget,
      );
      final resend = find.text('ابعت لينك التأكيد تاني');
      expect(resend, findsOneWidget);

      await tester.tap(resend);
      await tester.pumpAndSettle();

      expect(auth.resendCalls, 1);
      expect(auth.codesSentTo.last, 'a@b.com');
      expect(
        find.text('بعتنا لينك تأكيد جديد على a@b.com. لو مش لاقيه، بص في الـ Spam.'),
        findsOneWidget,
      );
    });

    testWidgets('محاولات كتير: رسالة استنى شوية', (tester) async {
      final auth = FakeAuth()
        ..signInError = AuthException('Request rate limit reached');
      await tester.pumpWidget(signInApp(auth));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextFormField).at(0), 'a@b.com');
      await tester.enterText(find.byType(TextFormField).at(1), 'secret1');
      await tester.tap(find.widgetWithText(FilledButton, 'دخول'));
      await tester.pumpAndSettle();

      expect(find.text('محاولات كتير، استنى شوية وجرب.'), findsOneWidget);
      expect(find.text('ابعت لينك التأكيد تاني'), findsNothing);
    });

    testWidgets('رسالة انتهاء الجلسة بتظهر أول ما الشاشة تفتح', (tester) async {
      await tester.pumpWidget(
        signInApp(FakeAuth(), notice: 'جلستك خلصت — ادخل تاني بنفس الإيميل والباسورد.'),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('جلستك خلصت — ادخل تاني بنفس الإيميل والباسورد.'),
        findsOneWidget,
      );
    });
  });

  group('حذف الحساب', () {
    test('جلسة خلصت وقت الحذف: رسالة عربية مفهومة', () {
      expect(
        AuthService.arabicError(
          AuthException('الجلسة خلصت — ادخل تاني وبعدين جرّب الحذف'),
        ),
        'الجلسة خلصت — ادخل تاني وبعدين جرّب الحذف',
      );
    });

    test('رفض السيرفر بيتقال بكود الحالة بدل رسالة فاضية', () {
      expect(
        AuthService.arabicError(
          AuthException('السيرفر رفض الحذف (كود 500)'),
        ),
        'السيرفر رفض الحذف (كود 500)',
      );
    });
  });
}
