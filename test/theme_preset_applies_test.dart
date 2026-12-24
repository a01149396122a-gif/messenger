import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/app.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/data/theme_preset_service.dart';
import 'package:messenger/theme/app_theme.dart';

/// السمة بتتبني من `activePreset`/`activeDesign` (شوف `AppTheme.dark`)،
/// و`MaterialApp` لازم يسمع عليهم. قبل الإصلاح: اختيار الباليت كان بيتحفظ
/// ويبان في شاشة المظهر بس، و`MaterialApp` بيفضل شايل نفس `ThemeData` القديم
/// لحد إعادة التشغيل. التست ده بيقيس اللي المستخدم بيشوفه.
void main() {
  testWidgets('تبديل الباليت بيوصل لسمة التطبيق من غير إعادة تشغيل',
      (tester) async {
    ThemePresetService.instance.apply(ThemePreset.emerald);
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MessengerApp());
    await tester.pump();
    // شجرة التطبيق بتحتاج Supabase مهيّأ (AuthGate). إحنا بنقيس
    // `MaterialApp` اللي فوق، فبنستنزف استثناءات الشجرة تحته.
    while (tester.takeException() != null) {}

    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));

    final ThemeData before = app().darkTheme!;

    ThemePresetService.instance.apply(ThemePreset.ocean);
    await tester.pump();
    while (tester.takeException() != null) {}

    final ThemeData after = app().darkTheme!;
    expect(identical(before, after), isFalse,
        reason: 'الماتيريال آب لازم يعيد البناء لما الباليت تتغيّر — '
            'قبل الإصلاح كان بيفضل شايل نفس الـThemeData');
    expect(ThemeModeService.instance.mode.value, ThemeMode.dark,
        reason: 'التبديل مش بيعتمد على تغيير الوضع');
  });
}
