import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('الوضع الافتراضي داكن قبل أي اختيار', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ThemeModeService.instance.load();
    expect(ThemeModeService.instance.mode.value, ThemeMode.dark);
  });

  // الوضع الفاتح **مقفول بقرار منتج**: الباليتة بتفرض أسطحها مهما كان
  // الـbrightness، والخيار مش معروض في الإعدادات أصلًا (شوف
  // appearance_screen.dart). فالتست بيقيس الحفظ والرجوع بـ«حسب النظام»،
  // والقيمة القديمة «light» بيتأكد إنها بتتطبّع للداكن في تست لوحده تحت.
  test('الاختيار بيتحفظ وبيرجع بعد إعادة التشغيل', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await ThemeModeService.instance.set(ThemeMode.system);
    expect(ThemeModeService.instance.mode.value, ThemeMode.system);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme_mode'), 'system');
    expect(ThemeModeService.parse(prefs.getString('theme_mode')), ThemeMode.system);
  });

  test('«فاتح» محفوظة من نسخة قديمة بتتطبّع للداكن', () {
    expect(ThemeModeService.parse('light'), ThemeMode.dark,
        reason: 'الفاتح مقفول: القيمة القديمة ما تسيبش التطبيق على ثيم مش متظبّط');
  });

  test('قيمة غريبة أو فاضية = داكن', () {
    expect(ThemeModeService.parse(null), ThemeMode.dark);
    expect(ThemeModeService.parse(''), ThemeMode.dark);
    expect(ThemeModeService.parse('nonsense'), ThemeMode.dark);
    expect(ThemeModeService.parse('system'), ThemeMode.system);
  });

  test('أسماء الأوضاع بالعربي', () {
    expect(ThemeModeService.label(ThemeMode.dark), 'داكن');
    expect(ThemeModeService.label(ThemeMode.light), 'فاتح');
    expect(ThemeModeService.label(ThemeMode.system), 'حسب النظام');
  });
}
