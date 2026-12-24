// شاشات الإعدادات: العناصر اللي مسح الشاشات قال عليها «مفيش أثر».
// بنتحقق من الأثر الحقيقي (حالة محفوظة) بدل ما نصدّق القراءة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/theme_preset_service.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('اختيار باليت في المظهر بيتحفظ فعلًا', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AppearanceScreen(),
    ));
    await tester.pumpAndSettle();

    final before = ThemePresetService.instance.value;
    // نختار باليت مختلف عن اللي شغال.
    final target = ThemePreset.values.firstWhere((p) => p != before);
    final label = target == ThemePreset.ocean ? 'أزرق' : 'زمردي';
    final finder = find.text(label);
    expect(finder, findsWidgets, reason: 'خيار «$label» لازم يبان');
    await tester.tap(finder.first);
    await tester.pumpAndSettle();

    expect(ThemePresetService.instance.value, target,
        reason: 'الدوس على الباليت لازم يغيّر الحالة الشغالة');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_preset'), isNotNull,
        reason: 'الاختيار لازم يتخزن مش يفضل في الذاكرة بس');
  });
}
