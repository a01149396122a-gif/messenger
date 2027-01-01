import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'dart:typed_data';

import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/avatar_service.dart';
import 'package:messenger/features/auth/forgot_password_sheet.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/profile/delete_account_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';

import 'fake_repository.dart';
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
  Object? signOutError;
  Object? signOutEverywhereError;
  int? sessionCountValue;
  int signOutEverywhereCalls = 0;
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
  Future<int?> sessionCount() async => sessionCountValue;

  @override
  Future<void> signOutEverywhere() async {
    signOutEverywhereCalls++;
    if (signOutEverywhereError != null) throw signOutEverywhereError!;
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    if (signOutError != null) throw signOutError!;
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

    test('حساب مقفول من السيرفر بيقول مقفول مش رسالة إنجليزي', () {
      expect(
        AuthService.arabicError(AuthException('User is banned')),
        'الحساب ده مقفول. لو ده مش صح، كلّم الدعم.',
      );
    });

    test('بيانات الدخول الغلط زي ما هي', () {
      expect(
        AuthService.arabicError(
          AuthException('Invalid login credentials'),
        ),
        'الإيميل أو كلمة السر غلط.',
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
      expect(find.text('غيّر كلمة السر'), findsOneWidget);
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
        find.widgetWithText(TextField, 'كلمة السر الجديدة'),
        'newpass1',
      );
      await tester.tap(find.text('غيّر كلمة السر'));
      await tester.pumpAndSettle();

      expect(
        find.text('الكود غلط أو انتهت مدته. اطلب كود جديد وجرّب تاني.'),
        findsOneWidget,
      );
      // لسه في خطوة الكود — مش رجع لخطوة الإيميل ولا قال إنه نجح
      expect(find.text('غيّر كلمة السر'), findsOneWidget);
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
      // بيمشي بالوقت لحد ما يخلص. بنفصل فريمين: واحد لبدء الـfuture وواحد
      // لـsetState اللي بعده (الإرسال بقى async كامل).
      await tester.pump();
      await tester.pump();
      await tester.pump();

      // الأرقام في الواجهة عربية-هندية (Ar.number)، فالعدّاد ٦٠ مش 60.
      final waiting = find.text('ابعت تاني بعد ٦٠ ثانية');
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
      // النص القديم «بعتنا كود جديد على …» اتشال بقصد: السيرفر بيرجّع نجاح
      // حتى لو الإيميل مش متسجل، فالنص ده كان بيأكد للمستخدم إن الإيميل
      // مسجل (تسريب وجود حساب). الصياغة بقت محايدة —
      // `AuthService.recoveryNeutral` (`auth_service.dart:403`).
      expect(find.text(AuthService.recoveryNeutral), findsOneWidget);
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
        find.widgetWithText(TextField, 'كلمة السر الجديدة'),
        'newpass1',
      );
      await tester.tap(find.text('غيّر كلمة السر'));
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
      expect(find.text('غيّر كلمة السر'), findsNothing);
    });
  });

  group('تسجيل حساب جديد', () {
    /// بيملا نموذج التسجيل كله — بالاسم مش بالترتيب، عشان لو حقل اتضاف
    /// أو اتحرك النموذج ما يبقاش الاختبار بيفشل من غير سبب حقيقي.
    Future<void> fillSignUp(WidgetTester tester) async {
      await tester.enterText(
          find.widgetWithText(TextFormField, 'اسمك'), 'عبدالله');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'اسم المستخدم'), 'abdullah');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'الإيميل'), 'a@b.com');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'كلمة السر'), 'secret12');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'أكد كلمة السر'), 'secret12');
      await tester.pump();
    }

    Future<void> openSignUp(WidgetTester tester, FakeAuth auth) async {
      await tester.pumpWidget(signInApp(auth));
      await tester.pumpAndSettle();
      // الفورم بقى أطول (شريط التاب + كارت النموذج)، فزرار التبديل بيطلع
      // تحت الشاشة على 600px — بنسكرول له زي المستخدم.
      await tester.ensureVisible(find.text('معنديش حساب — أعمل واحد'));
      await tester.pump();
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

      await fillSignUp(tester);
      // النموذج طويل: زرار «إنشاء حساب» بيطلع تحت الشاشة، فلازم نسكرول
      // له قبل اللمس (زي ما المستخدم بيعمل).
      final submit = find.widgetWithText(FilledButton, 'إنشاء حساب');
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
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

      await fillSignUp(tester);
      // النموذج طويل: زرار «إنشاء حساب» بيطلع تحت الشاشة، فلازم نسكرول
      // له قبل اللمس (زي ما المستخدم بيعمل).
      final submit = find.widgetWithText(FilledButton, 'إنشاء حساب');
      await tester.ensureVisible(submit);
      await tester.pump();
      await tester.tap(submit);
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

      await tester.enterText(
          find.widgetWithText(TextFormField, 'الإيميل'), 'a@b.com');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'كلمة السر'), 'secret12');
      // زرار «دخول» تحت الشاشة على 600px بعد ما الفورم كبر.
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'دخول'));
      await tester.pump();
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
        find.text('بعتنا لينك تأكيد جديد على a@b.com. لو مش لاقيه، بص في مجلد الرسايل غير المرغوبة.'),
        findsOneWidget,
      );
    });

    testWidgets('محاولات كتير: رسالة استنى شوية', (tester) async {
      final auth = FakeAuth()
        ..signInError = AuthException('Request rate limit reached');
      await tester.pumpWidget(signInApp(auth));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.widgetWithText(TextFormField, 'الإيميل'), 'a@b.com');
      await tester.enterText(
          find.widgetWithText(TextFormField, 'كلمة السر'), 'secret12');
      // زرار «دخول» تحت الشاشة على 600px بعد ما الفورم كبر.
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'دخول'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'دخول'));
      await tester.pumpAndSettle();

      expect(find.text('محاولات كتير، استنى شوية وجرّب.'), findsOneWidget);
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

  group('صورة البروفايل', () {
    test('فشل رفع الصورة بيقول للمستخدم إنها مرفعتش، مش «خطأ غير متوقع»',
        () {
      final message = AuthService.arabicError(
        const AvatarUploadFailed('upload 500'),
      );
      expect(message.contains('الصورة مرفعتش'), isTrue);
      expect(message, isNot(AuthService.unexpectedError));
    });

    test('سبب رفض الصورة بيوصل زي ما هو', () {
      expect(
        AuthService.arabicError(
          const AvatarRejected('الصورة كبيرة أوي — لازم تكون أقل من 200 ك.ب.'),
        ),
        'الصورة كبيرة أوي — لازم تكون أقل من 200 ك.ب.',
      );
    });

    test('صورة أكبر من الحد بتترفض قبل ما تتحاول ترفع', () async {
      final uploader = _RecordingUploader();
      final service = AvatarService(uploader: uploader);
      final big = Uint8List(AvatarService.maxBytes + 1);

      await expectLater(
        service.upload(uid: 'u1', jpeg: big),
        throwsA(isA<AvatarRejected>()),
      );
      expect(uploader.uploads, 0);
    });

    test('صورة في الحد بتروح للرفع فعلًا وبترجّع مسارها', () async {
      final uploader = _RecordingUploader();
      final service = AvatarService(uploader: uploader);

      final path = await service.upload(uid: 'u1', jpeg: Uint8List(1024));

      expect(uploader.uploads, 1);
      expect(path, startsWith('avatar/u1/'));
    });
  });

  group('تغيير الاسم', () {
    testWidgets('الاسم بيتقص عند 40 حرف زي شاشة الحساب', (tester) async {
      final auth = FakeAuth();
      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ProfileScreen(repository: repo, auth: auth, me: repo.me),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الاسم الظاهر'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'الاسم الظاهر'),
        'ا' * 60,
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(repo.savedDisplayName, isNotNull);
      expect(repo.savedDisplayName!.length, 40);
    });

    testWidgets('اسم فاضي بيقول للمستخدم اكتب اسمك بدل ما يفضل ساكت',
        (tester) async {
      final auth = FakeAuth();
      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ProfileScreen(repository: repo, auth: auth, me: repo.me),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.text('الاسم الظاهر'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'الاسم الظاهر'),
        '   ',
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();

      expect(find.text('اكتب اسمك'), findsOneWidget);
      expect(repo.savedDisplayName, isNull);
    });
  });

  group('تسجيل الخروج', () {
    testWidgets('الخروج بيكمل حتى لو إلغاء توكن الإشعارات فشل',
        (tester) async {
      // Firebase مش متظبط في الاختبار، فإلغاء التوكن بيرمي — وده بالظبط
      // السيناريو اللي كان بيوقف الخروج في نصه قبل الإصلاح.
      final auth = FakeAuth();
      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ProfileScreen(repository: repo, auth: auth, me: repo.me),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('الإعدادات'));
      await tester.pumpAndSettle();
      // زرار الخروج آخر الإعدادات — محتاج سكرول.
      await tester.scrollUntilVisible(
        find.text('تسجيل الخروج'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'خروج'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 1);
    });

    testWidgets('فشل الخروج نفسه بيقول للمستخدم بدل ما يفضل ساكت',
        (tester) async {
      final auth = FakeAuth()..signOutError = AuthException('Failed host lookup: network is down');
      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: ProfileScreen(repository: repo, auth: auth, me: repo.me),
      ));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('الإعدادات'));
      await tester.pumpAndSettle();
      // زرار الخروج آخر الإعدادات — محتاج سكرول.
      await tester.scrollUntilVisible(
        find.text('تسجيل الخروج'),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('تسجيل الخروج'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'خروج'));
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      });
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 1);
      // الرسالة بقت عربي: «الخروج مكملش. جرّب تاني.»
      expect(find.textContaining('مفيش نت'), findsOneWidget);
    });
  });

  group('اخرج من كل الأجهزة', () {
    Future<void> openSettings(WidgetTester tester, FakeAuth auth) async {
      final repo = FakeRepository();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: SettingsScreen(
          repository: repo,
          auth: auth,
          me: repo.me,
          onSignOut: () async {},
        ),
      ));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('اخرج من كل الأجهزة'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    }

    test('نص عدد الأجهزة بالعربي صح في كل الحالات', () {
      expect(SettingsScreen.otherDevicesLabel(0), 'الجهاز ده بس');
      expect(SettingsScreen.otherDevicesLabel(1), 'الجهاز ده وجهاز تاني واحد');
      expect(SettingsScreen.otherDevicesLabel(2), 'الجهاز ده وجهازين تانيين');
      expect(SettingsScreen.otherDevicesLabel(3), 'الجهاز ده و3 أجهزة تانية');
      expect(SettingsScreen.otherDevicesLabel(12), 'الجهاز ده و12 جهاز تاني');
    });

    testWidgets('بيقول كام جهاز هيتطرد قبل ما ينفّذ', (tester) async {
      final auth = FakeAuth()..sessionCountValue = 3;
      await openSettings(tester, auth);

      await tester.tap(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();

      expect(find.textContaining('الجهاز ده وجهازين تانيين'), findsOneWidget);
      expect(auth.signOutEverywhereCalls, 0);

      await tester.tap(find.text('اخرج من الكل'));
      await tester.pumpAndSettle();

      expect(auth.signOutEverywhereCalls, 1);
    });

    testWidgets('لو العدد مش معروف بيقول كل الأجهزة بدل رقم غلط',
        (tester) async {
      final auth = FakeAuth(); // sessionCountValue = null
      await openSettings(tester, auth);

      await tester.tap(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('ومن كل جهاز تاني داخل بنفس الحساب'),
        findsOneWidget,
      );
    });

    testWidgets('الإلغاء مش بيطرد أي جهاز', (tester) async {
      final auth = FakeAuth()..sessionCountValue = 2;
      await openSettings(tester, auth);

      await tester.tap(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();

      expect(auth.signOutEverywhereCalls, 0);
    });

    testWidgets('فشل الطرد بيقول للمستخدم السبب', (tester) async {
      final auth = FakeAuth()
        ..sessionCountValue = 2
        ..signOutEverywhereError = AuthException('Failed host lookup: network is down');
      await openSettings(tester, auth);

      await tester.tap(find.text('اخرج من كل الأجهزة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('اخرج من الكل'));
      await tester.pumpAndSettle();

      expect(auth.signOutEverywhereCalls, 1);
      // خطأ الشبكة بيوصف نفسه: «مفيش نت — جرّب تاني لما الشبكة ترجع.»
      expect(find.textContaining('مفيش نت'), findsOneWidget);
    });
  });

  group('حذف الحساب', () {
    testWidgets('زرار الحذف مقفول لحد ما تتكتب الكلمة بالظبط، وبعدها بيحذف',
        (tester) async {
      final auth = FakeAuth();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: DeleteAccountScreen(auth: auth),
      ));
      await tester.pumpAndSettle();

      FilledButton button() => tester.widget<FilledButton>(
            find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا'),
          );
      expect(button().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة التأكيد'),
        'احذف حسابى', // همزة/ياء مختلفة — مش الكلمة بالظبط
      );
      await tester.pump();
      expect(button().onPressed, isNull);

      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة التأكيد'),
        DeleteAccountScreen.confirmWord,
      );
      await tester.pump();
      expect(button().onPressed, isNotNull);

      final deleteButton =
          find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا');
      await tester.ensureVisible(deleteButton);
      await tester.pump();
      // runAsync: بعد الحذف الشاشة بتنضّف تخزين محلي (ملفات) قبل الخروج،
      // وده بيتحتاج وقت حقيقي. ومش pumpAndSettle لأن الزرار بيفضل لودر
      // لحد ما الشاشة تتغيّر من برّه.
      await tester.runAsync(() async {
        await tester.tap(deleteButton);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      expect(auth.deleteCalls, 1);
      expect(auth.signOutCalls, 1);
    });

    testWidgets('فشل الحذف بيقول السبب الحقيقي والحساب زي ما هو',
        (tester) async {
      final auth = FakeAuth()
        ..deleteError =
            const AuthException('جرّبت الحذف كتير — استنى شوية وجرّب تاني');
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: DeleteAccountScreen(auth: auth),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة التأكيد'),
        DeleteAccountScreen.confirmWord,
      );
      await tester.pump();
      final deleteButton =
          find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا');
      await tester.ensureVisible(deleteButton);
      await tester.pump();
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();

      expect(auth.signOutCalls, 0);
      expect(
        find.textContaining('الحذف متمّش: جرّبت الحذف كتير — استنى شوية وجرّب تاني'),
        findsOneWidget,
      );
      expect(find.textContaining('الحساب زي ما هو'), findsOneWidget);
    });

    testWidgets('لو الخروج المحلي فشل بعد حذف ناجح مش بنقول إن الحذف فشل',
        (tester) async {
      final auth = FakeAuth()..signOutError = Exception('network');
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: DeleteAccountScreen(auth: auth),
      ));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'كلمة التأكيد'),
        DeleteAccountScreen.confirmWord,
      );
      await tester.pump();
      final deleteButton =
          find.widgetWithText(FilledButton, 'احذف الحساب نهائيًا');
      await tester.ensureVisible(deleteButton);
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tap(deleteButton);
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      expect(auth.deleteCalls, 1);
      expect(find.textContaining('الحذف متمّش'), findsNothing);
    });

    test('رد الدالة بيتحوّل لرسالة عربية: 401 و429 وغيرهم', () {
      expect(
        AuthService.deleteFailureMessage(401, null).message,
        'الجلسة خلصت — ادخل تاني وبعدين جرّب الحذف',
      );
      expect(
        AuthService.deleteFailureMessage(429, null).message,
        'جرّبت الحذف كتير — استنى شوية وجرّب تاني',
      );
      expect(
        AuthService.deleteFailureMessage(500, <String, dynamic>{'detail': 'Auth رفض الحذف'}).message,
        'Auth رفض الحذف',
      );
      expect(
        AuthService.deleteFailureMessage(500, null).message,
        'السيرفر رفض الحذف (كود ٥٠٠)',
      );
    });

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
          AuthException('السيرفر رفض الحذف (كود ٥٠٠)'),
        ),
        'السيرفر رفض الحذف (كود ٥٠٠)',
      );
    });
  });
}


/// رافع صور وهمي: بيسجّل النداءات من غير أي شبكة.
class _RecordingUploader implements AvatarUploader {
  int uploads = 0;
  final List<String> deleted = <String>[];

  @override
  Future<String> upload({required String uid, required Uint8List jpeg}) async {
    uploads++;
    return avatarPathFor(uid);
  }

  @override
  Future<void> delete(String path) async {
    deleted.add(path);
  }
}
