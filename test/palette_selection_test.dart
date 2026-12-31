import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/app.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// باليت التطبيق: مصدر واحد (`PaletteStore` ← `AppTheme`)، أربع باليتات
/// حقيقية، اختيار بيبان فورًا وبيتحفظ. قبل كده كان في طبقة `ThemePreset`
/// تانية بتوعد بالاختيار وألوان التطبيق مابتتغيّرش خالص.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PaletteStore.reset();
  });

  testWidgets('شاشة المظهر بتعرض الأربعة بالاسم والوصف', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AppearanceScreen(),
    ));
    await tester.pumpAndSettle();

    for (final AppPalette palette in AppPalette.presets) {
      expect(find.text(paletteLabels[palette.name]!), findsOneWidget,
          reason: '${palette.name} لازم تبان في الشاشة');
      expect(find.text(paletteDescriptions[palette.name]!), findsOneWidget,
          reason: '${palette.name} لازم يكون ليها وصف');
    }
  });

  testWidgets('الاختيار بيغيّر سمة التطبيق فورًا', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MessengerApp());
    await tester.pump();
    // الشجرة تحت `MaterialApp` بتحتاج Supabase مهيّأ؛ إحنا بنقيس اللي فوق.
    while (tester.takeException() != null) {}

    MaterialApp app() => tester.widget<MaterialApp>(find.byType(MaterialApp));
    final ThemeData before = app().darkTheme!;

    await PaletteStore.select(AppPalette.golden);
    await tester.pump();
    while (tester.takeException() != null) {}

    final ThemeData after = app().darkTheme!;
    expect(identical(before, after), isFalse,
        reason: 'الماتيريال آب لازم يعيد البناء لما الباليت تتغيّر');
    expect(after.colorScheme.primary, isNot(before.colorScheme.primary),
        reason: 'اللون لازم يتغيّر فعلًا، مش الشكل بس');
  });

  test('الاختيار بيتحفظ وبيترجع بعد إعادة التشغيل', () async {
    await PaletteStore.select(AppPalette.imperialOled);
    expect(PaletteStore.current.value.name, 'imperialOled');

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_palette_preset'), 'imperialOled',
        reason: 'الاختيار لازم يتخزن على الجهاز');

    // إعادة تشغيل: الحالة بترجع للافتراضي والتحميل بيقرا المحفوظ.
    PaletteStore.reset();
    // الافتراضي اتغيّر لـluxury (palette_store.dart:19) — التست بيثبت إن
    // إعادة التشغيل بترجّع الافتراضي، مش إن الافتراضي اسمه waDark.
    expect(PaletteStore.current.value.name, 'luxury');
    await PaletteStore.load();
    expect(PaletteStore.current.value.name, 'imperialOled',
        reason: 'التحميل عند بدء التطبيق لازم يرجّع اختيار المستخدم');
  });

  test('كل باليتة بتدّي سمة مختلفة — مفيش باليتة ديكور', () {
    final Set<String> signatures = <String>{};
    for (final AppPalette palette in AppPalette.presets) {
      final ThemeData theme =
          AppTheme.build(brightness: Brightness.dark, palette: palette);
      signatures.add(<Object>[
        theme.scaffoldBackgroundColor.toARGB32(),
        theme.colorScheme.primary.toARGB32(),
        theme.cardColor.toARGB32(),
      ].join('|'));
    }
    expect(signatures, hasLength(AppPalette.presets.length),
        reason: 'أي باليتة بتطلع نفس ألوان التانية = اختيار وهمي');
  });
}
