import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// نظام الوقت اللي المستخدم بيختاره: 12 ساعة (افتراضي) ولا 24 ساعة.
enum ClockFormat { h12, h24 }

/// إعداد 12/24 ساعة، محفوظ بين التشغيلات.
///
/// نفس نمط [ThemeModeService]: قيمة واحدة بيتسمع عليها، وكل حاجة بتعرض وقت
/// بتعيد الرسم لما تتغير (الربط في app.dart).
///
/// الافتراضي **12 ساعة** — ده قرار المستخدم.
class TimeFormatService {
  TimeFormatService._();

  static final TimeFormatService instance = TimeFormatService._();

  static const String _key = 'clock_format';

  /// النظام الحالي. أي ويدجت بيسمع عليه بيتحدّث لوحده.
  final ValueNotifier<ClockFormat> format =
      ValueNotifier<ClockFormat>(ClockFormat.h12);

  bool _loaded = false;

  /// بيقرا الاختيار المحفوظ مرة واحدة عند بدء التطبيق.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      format.value = parse(prefs.getString(_key));
    } catch (_) {
      // مفيش تخزين (أول تشغيل أو بلجن مش جاهز): 12 ساعة.
      format.value = ClockFormat.h12;
    }
  }

  Future<void> set(ClockFormat value) async {
    format.value = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, value.name);
    } catch (_) {
      // الاختيار شغال في الجلسة دي بس؛ مش حرج.
    }
  }

  /// 'h12' / 'h24'، وأي حاجة تانية = 12 ساعة.
  static ClockFormat parse(String? raw) {
    return raw == 'h24' ? ClockFormat.h24 : ClockFormat.h12;
  }

  static String label(ClockFormat value) {
    return value == ClockFormat.h24 ? '24 ساعة' : '12 ساعة';
  }

  /// مثال جنب كل اختيار في الإعدادات عشان الفرق يبان من غير ما يقفل الشاشة.
  static String example(ClockFormat value) {
    return value == ClockFormat.h24 ? '21:05' : '9:05 م';
  }
}
