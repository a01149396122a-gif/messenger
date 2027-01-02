import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// زر «تسجيل خروج» في البروفايل: لازم يفتح ديالوج التأكيد.
///
/// الفحص على البناء المنشور قال إن الزرار مش بيستجيب (8 ضغطات ومفيش رد)
/// بينما صفوف تانية على نفس الشاشة شغالة. الاختبار ده بيثبت/بينفي إن
/// المسار نفسه سليم في الكود.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('زر تسجيل خروج بيفتح ديالوج التأكيد', (tester) async {
    final repo = FakeRepository();
    var signedOut = false;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      // زر الخروج مكانه آخر شاشة الإعدادات (مش البروفايل) — زي ما اتفقنا
      // مع صاحب المشروع.
      home: SettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
        onSignOut: () async => signedOut = true,
      ),
    ));
    await tester.pumpAndSettle();

    // الصفحة طويلة والقايمة lazy، فالزر مش مبني غير لما نوصل له.
    await tester.scrollUntilVisible(
      find.text('تسجيل الخروج'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();

    // **الشاشة بقت بتسأل الأول** (وفيها اختيار مسح الكاش) — التست كان
    // بيفترض خروج على الطول. بنأكد، وبعدها بنتأكد إن الكولباك وصل.
    expect(find.text('خروج'), findsOneWidget, reason: 'الحوار بيسأل الأول');
    await tester.tap(find.text('خروج'));
    await tester.pumpAndSettle();
    expect(signedOut, isTrue);
  });
}
