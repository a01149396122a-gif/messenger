// لقطة (golden) لصفحة الإشعارات الحقيقية — نفس شجرة الودجت اللي التطبيق
// بيرسمها — وفي آخرها صف «إرسال إشعار تجريبي» بزر نص أخضر.
//
// دي **رندر لشجرة ودجت التطبيق** في اختبار معزول (مفيش شبكة ومفيش بلجنات،
// والبيانات كلها وهمية)، مش تصوير شاشة من جهاز.
//
// flutter test test/audit/notifications_test_button_shot_test.dart --update-goldens
// ignore_for_file: deprecated_member_use
// نفس التنبيه اللي في كل ملفات التستات التانية اللي بتستورد material.dart
// (الريبو كله بيستوردها كده)، ومش من شغلي أغيّر نمط الاستيراد في الريبو.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('لقطة صفحة الإشعارات بصف الإشعار التجريبي', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // 412×1600: عرض موبايل عادي، وارتفاع كافي إن الصفحة كلها تتبني وتترسم
    // في لقطة واحدة (الصف الجديد في آخرها).
    tester.view.physicalSize = const Size(412, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      // المسار الحقيقي بيتستبدل بواحد مابيعرضش إشعار فعلًا: اللقطة مش
      // محتاجة بلجن إشعارات، ومفيش أي حاجة بتخرج من الاختبار.
      home: NotificationsSettingsScreen(sendTestNotification: () async => true),
    ));
    await _settle(tester);

    expect(find.text('إرسال إشعار تجريبي'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'إرسال'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/notifications_test_button_412.png'),
    );
  });
}
