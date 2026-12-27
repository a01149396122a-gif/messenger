// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/update/update_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// شاشة «إعدادات تحديث التطبيق»: قسمين، صفّين بمفتاح، والمفتاحان
/// بيتحفظوا في SharedPreferences.
void main() {
  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: UpdateSettingsScreen(version: '0.3.150+330'),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('القسمين والصفّين ظاهرين', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);

    expect(find.text('تحديثات التطبيق'), findsOneWidget);
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('تحديث Kokly تلقائيًا'), findsOneWidget);
    expect(find.text('تحديث Kokly متوفر'), findsOneWidget);
    // الرقم كامل، مش مقصوص.
    expect(find.textContaining('0.3.150+330'), findsOneWidget);
  });

  testWidgets('المفتاح بيتحفظ وبيتقري تاني', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);

    // الافتراضي مفتوح.
    expect(SharedPreferences.getInstance().then((p) => p.getBool(
        UpdateSettingsScreen.notifyKey)), completion(isNull));

    await tester.tap(find.byKey(const ValueKey<String>('update_notify_row')));
    await tester.pumpAndSettle();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool(UpdateSettingsScreen.notifyKey), isFalse);

    // وإعادة الفتح بتقرا القيمة المحفوظة.
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    final Switch toggle = tester.widget<Switch>(find.byType(Switch).last);
    expect(toggle.value, isFalse);
  });
}
