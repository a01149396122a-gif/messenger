import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_palette.dart';

/// الباليت المختارة، محفوظة على الجهاز.
///
/// التطبيق كله بيقرا من هنا، فتبديل الثيم بيحصل من قيمة واحدة ومن غير
/// إعادة تشغيل. الافتراضي `luxury` — الزمردي على أسود عميق
/// (#070A0D / #00B58E) حسب مواصفة UI-01. باقي البريستات (واتساب داكن،
/// ذهبي، أسود صافي، إمبراطوري) متاحة للمستخدم يختارها من الإعدادات.
class PaletteStore {
  PaletteStore._();

  static const String _key = 'app_palette_preset';

  /// الباليت الحالية. أي ويدجت عايز يتبني من جديد لما تتغير يسمع هنا.
  static final ValueNotifier<AppPalette> current =
      ValueNotifier<AppPalette>(AppPalette.luxury);

  static bool _loaded = false;

  /// بتتنادى مرة واحدة عند بدء التطبيق.
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_key);
      if (stored != null) current.value = AppPalette.byName(stored);
    } catch (_) {
      // تفضيلات مش متاحة (أول تشغيل أو اختبار): نكمل بالافتراضي.
    }
  }

  static Future<void> select(AppPalette palette) async {
    current.value = palette;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, palette.name);
    } catch (_) {
      // الاختيار بيسري في الجلسة حتى لو الحفظ فشل.
    }
  }

  @visibleForTesting
  static void reset() {
    _loaded = false;
    current.value = AppPalette.luxury;
  }
}
