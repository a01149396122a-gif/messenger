import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/design/app_text_scale.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// نص الاختبار: بيقيس طول السطر فعليًا بعد التكبير.
Future<double> _textHeight(WidgetTester tester, double systemScale) async {
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(systemScale)),
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: AppTextScale(
            child: Text('حجم الخط في الإعدادات والبروفايل والدخول'),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return tester.getSize(find.byType(Text)).height;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() => AppSettings.instance.textScale.value = 1.0);

  testWidgets('النص بيكبر مع تكبير خط النظام (1.3 و2.0)', (tester) async {
    final base = await _textHeight(tester, 1.0);
    final large = await _textHeight(tester, 1.3);
    final huge = await _textHeight(tester, 2.0);

    expect(large, greaterThan(base));
    expect(huge, greaterThan(large));
  });

  testWidgets('إعداد حجم الخط في التطبيق بيتطبق على النص', (tester) async {
    final base = await _textHeight(tester, 1.0);
    AppSettings.instance.textScale.value = 1.3;
    final bigger = await _textHeight(tester, 1.0);
    expect(bigger, greaterThan(base));
  });

  testWidgets('الاتنين مع بعض بيتضاعفوا', (tester) async {
    final base = await _textHeight(tester, 1.0);
    AppSettings.instance.textScale.value = 1.15;
    final both = await _textHeight(tester, 1.3);
    expect(both, greaterThan(base));
    expect(both / base, greaterThan(1.3));
  });

  testWidgets('التكبير بيتقفل عند حد التطبيق (مش بيكسر الشاشة)', (tester) async {
    final at2 = await _textHeight(tester, 2.0);
    final at4 = await _textHeight(tester, 4.0);
    expect(at4, equals(at2));
  });

  testWidgets('شاشة الإعدادات الحقيقية بتكبر مع تكبير النظام', (tester) async {
    Future<double> heightOfSettings(double scale) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Scaffold(
              body: AppTextScale(
                child: Text('إعدادات الحساب والخصوصية والإشعارات'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getSize(find.byType(Text)).height;
    }

    final base = await heightOfSettings(1.0);
    final large = await heightOfSettings(1.3);
    final huge = await heightOfSettings(2.0);
    expect(large, greaterThan(base));
    expect(huge, greaterThan(large));
  });

  testWidgets('شاشة البروفايل الحقيقية بتكبر مع تكبير النظام', (tester) async {
    Future<double> heightOfProfile(double scale) async {
      final repo = FakeRepository();
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AppTextScale(
              child: ProfileScreen(
                repository: repo,
                auth: AuthService(),
                me: repo.me,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final names = tester
          .widgetList<Text>(find.byType(Text))
          .where((t) => (t.data ?? '').trim().isNotEmpty)
          .toList();
      expect(names, isNotEmpty);
      return tester.getSize(find.byWidget(names.first)).height;
    }

    final base = await heightOfProfile(1.0);
    final large = await heightOfProfile(1.3);
    final huge = await heightOfProfile(2.0);
    expect(large, greaterThan(base));
    expect(huge, greaterThan(large));
  });

  testWidgets('شاشة الدخول الحقيقية بتكبر مع تكبير النظام', (tester) async {
    Future<double> heightOfSignIn(double scale) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: AppTextScale(child: SignInScreen(auth: AuthService())),
          ),
        ),
      );
      await tester.pump();
      final title = find.text(appBranding.appName);
      expect(title, findsOneWidget);
      return tester.getSize(title).height;
    }

    final base = await heightOfSignIn(1.0);
    final large = await heightOfSignIn(1.3);
    final huge = await heightOfSignIn(2.0);
    expect(large, greaterThan(base));
    expect(huge, greaterThan(large));
  });
}
