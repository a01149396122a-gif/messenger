// لقطتان (golden) لشيت اختيار شكل الإشعار: واحدة لصف «الرسايل» وواحدة
// لصف «المكالمات» — رندر لشجرة ودجت التطبيق الحقيقية (نفس الشاشة الحقيقية
// والشيت الحقيقي) في اختبار معزول: مفيش شبكة، ولا بلجنات، ومفيش أي إشعار
// بيتبعت — الشيت بيتفتح وما بيتختارش فيه حاجة.
//
// flutter test test/audit/notification_off_sheet_shot_test.dart --update-goldens
// ignore_for_file: deprecated_member_use
// نفس تنبيه استيراد material.dart الموجود في كل ملفات التستات في الريبو.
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

/// بتفتح شيت شكل الإشعار لصف نوع، وبترجّع الشجرة كاملة زي ما هي.
Future<void> _openSheetFor(WidgetTester tester, String rowLabel) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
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
    home: const NotificationsSettingsScreen(),
  ));
  await _settle(tester);

  await tester.tap(find.text(rowLabel).last);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('لقطة شيت شكل الإشعار — الرسايل', (tester) async {
    await _openSheetFor(tester, 'الرسايل');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/notification_alert_sheet_off_412.png'),
    );
  });

  testWidgets('لقطة شيت شكل الإشعار — المكالمات', (tester) async {
    await _openSheetFor(tester, 'المكالمات');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/notification_alert_sheet_calls_412.png'),
    );
  });

  testWidgets('لقطة شيت شكل الإشعار — الحالات', (tester) async {
    await _openSheetFor(tester, 'الحالات');
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/notification_alert_sheet_status_412.png'),
    );
  });
}
