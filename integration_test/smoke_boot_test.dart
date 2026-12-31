import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:messenger/main.dart' as app;

/// أصغر تست ممكن: التطبيق بيفتح على محاكي أندرويد حقيقي، وأول فريم بيرسم،
/// ومفيش استثناء.
///
/// ليه موجود: `android-e2e.yml` بيقود المحاكي بـ`uiautomator` بالنص،
/// والتطبيق Flutter بيرسم على canvas — فشجرة الـuiautomator فاضية، وكل
/// تشغيلاته فشلت عند نفس النقطة (`uiautomator dump failed` ←
/// `TAP "composer" not on screen`). `integration_test` بيدوس على الويدجتس
/// مباشرة، فمش محتاج accessibility ولا نص على الشاشة.
///
/// **من غير أي حساب أو سر** — ده بيثبت إن المحاكي سليم قبل ما نبني عليه.
///
/// flutter test integration_test/smoke_boot_test.dart -d emulator-5554
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('التطبيق بيفتح وأول فريم بيرسم', (WidgetTester tester) async {
    await app.main();

    // الإقلاع فيه شغل شبكة/تخزين غير متزامن: بنسيب فريمات كفاية بدل
    // `pumpAndSettle` (اللي بيعلّق لو فيه مؤشر تحميل دايم).
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(tester.takeException(), isNull,
        reason: 'التطبيق رمى استثناء وهو بيفتح');
    expect(find.byType(MaterialApp), findsWidgets,
        reason: 'مفيش MaterialApp — يعني مفيش فريم اترسم');
  });
}
