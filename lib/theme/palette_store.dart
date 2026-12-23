import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_palette.dart';

/// الباليت المختارة، محفوظة على الجهاز.
///
/// التطبيق كله بيقرا من هنا، فتبديل الثيم بيحصل من قيمة واحدة ومن غير
/// إعادة تشغيل. الافتراضي بقى waDark — قيم واتساب الداكنة الحقيقية
/// (#0B141A / #005C4B / #202C33) — بعد ما كان waOled الأسود الصافي؛
/// الأسود الصافي فضل بريست متاح للمستخدم يختاره من الإعدادات.
class PaletteStore {
  PaletteStore._();

  static const String _key = 'app_palette_preset';

  /// الباليت الحالية. أي ويدجت عايز يتبني من جديد لما تتغير يسمع هنا.
  static final ValueNotifier<AppPalette> current =
      ValueNotifier<AppPalette>(AppPalette.waDark);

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
    current.value = AppPalette.waDark;
  }
}
