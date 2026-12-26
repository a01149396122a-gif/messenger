import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// وضع ألوان التطبيق (فاتح/داكن/حسب النظام) محفوظ بين التشغيلات.
///
/// الافتراضي **داكن** — ده قرار المستخدم: أول تشغيل بيفتح داكن، والفاتح
/// اختياري من الإعدادات.
class ThemeModeService {
  ThemeModeService._();

  static final ThemeModeService instance = ThemeModeService._();

  static const String _key = 'theme_mode';

  /// الوضع الحالي. أي ويدجت بيسمع عليه بيتحدّث لوحده.
  final ValueNotifier<ThemeMode> mode = ValueNotifier<ThemeMode>(ThemeMode.dark);

  bool _loaded = false;

  /// بيقرا الاختيار المحفوظ مرة واحدة عند بدء التطبيق.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      mode.value = parse(prefs.getString(_key));
    } catch (_) {
      // مفيش تخزين (أول تشغيل أو بلجن مش جاهز): الافتراضي الداكن.
      mode.value = ThemeMode.dark;
    }
  }

  Future<void> set(ThemeMode value) async {
    mode.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {
      // الاختيار شغال في الجلسة دي بس؛ مش حرج.
    }
  }

  /// 'light' / 'dark' / 'system'، وأي حاجة تانية = الداكن.
  static ThemeMode parse(String? raw) {
    switch (raw) {
      case 'light':
        // الوضع الفاتح مقفول دلوقتي: الباليتة بتفرض أسطحها مهما كان
        // الـbrightness، فالاختيار بيحفظ ويفضل داكن. بنطبّع أي قيمة قديمة
        // محفوظة للداكن عشان ما يفضلش التطبيق على ثيم مش متظبّط.
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      case 'dark':
      default:
        return ThemeMode.dark;
    }
  }

  static String label(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'فاتح';
      case ThemeMode.system:
        return 'حسب النظام';
      case ThemeMode.dark:
        return 'داكن';
    }
  }
}
