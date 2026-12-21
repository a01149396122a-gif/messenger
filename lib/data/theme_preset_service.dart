import 'package:shared_preferences/shared_preferences.dart';

import '../design/app_design.dart';
import '../theme/app_theme.dart';

/// الباليت المختارة (زمردي / أزرق) محفوظة بين التشغيلات.
///
/// نفس نمط [ThemeModeService]: القيمة الحقيقية في [activePreset] (ValueNotifier
/// الشاشات بتسمع عليه)، والخدمة دي بتحفظها وتقراها. أي تغيير بيحدّث كمان
/// [activeDesign] عشان ألوان المحادثة والبريستات اللي بتقرا منه تتغير معاها،
/// مش الثيم بس.
class ThemePresetService {
  ThemePresetService._();

  static final ThemePresetService instance = ThemePresetService._();

  static const String _key = 'theme_preset';

  bool _loaded = false;

  /// الباليت الشغالة دلوقتي (نفس [activePreset] اللي الشاشات بتسمع عليه).
  ThemePreset get value => activePreset.value;

  /// بيقرا الاختيار المحفوظ مرة واحدة عند بدء التطبيق.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    ThemePreset saved;
    try {
      final prefs = await SharedPreferences.getInstance();
      saved = parse(prefs.getString(_key));
    } catch (_) {
      // مفيش تخزين (أول تشغيل أو بلجن مش جاهز): الزمردي.
      saved = ThemePreset.emerald;
    }
    apply(saved);
  }

  /// بيحفظ الاختيار ويطبّقه على طول (التبديل فوري، والحركة بتاعة الثيم
  /// ٣٢٠ms من MaterialApp).
  Future<void> set(ThemePreset value) async {
    apply(value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {
      // الاختيار شغال في الجلسة دي بس؛ مش حرج.
    }
  }

  /// تطبيق بدون تخزين (للاستخدام الداخلي وللتستات).
  void apply(ThemePreset value) {
    activePreset.value = value;
    final AppDesign design = appDesigns[value.name] ?? appDesigns['emerald']!;
    if (!identical(activeDesign.value, design)) {
      activeDesign.value = design;
    }
  }

  /// 'ocean' = الأزرق، وأي حاجة تانية = الزمردي.
  static ThemePreset parse(String? raw) =>
      raw == 'ocean' ? ThemePreset.ocean : ThemePreset.emerald;

  static String label(ThemePreset preset) =>
      preset == ThemePreset.ocean ? 'أزرق' : 'زمردي';
}
