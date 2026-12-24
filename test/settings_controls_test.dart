// شاشات الإعدادات: العناصر اللي مسح الشاشات قال عليها «مفيش أثر».
// بنتحقق من الأثر الحقيقي (حالة محفوظة) بدل ما نصدّق القراءة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_palette.dart';
import 'package:messenger/theme/palette_store.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('اختيار باليت في المظهر بيتحفظ فعلًا', (tester) async {
    PaletteStore.reset();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AppearanceScreen(),
    ));
    await tester.pumpAndSettle();

    // نختار باليت مختلف عن اللي شغال.
    final target = AppPalette.presets.firstWhere(
        (AppPalette p) => p.name != PaletteStore.current.value.name);
    final finder = find.text(paletteLabels[target.name]!);
    expect(finder, findsWidgets, reason: 'خيار «${paletteLabels[target.name]}» لازم يبان');
    await tester.tap(finder.first);
    await tester.pumpAndSettle();

    expect(PaletteStore.current.value.name, target.name,
        reason: 'الدوس على الباليت لازم يغيّر الحالة الشغالة');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('app_palette_preset'), isNotNull,
        reason: 'الاختيار لازم يتخزن مش يفضل في الذاكرة بس');
  });
}
