import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// نظام الوقت: حسب جهاز المستخدم (افتراضي) / 12 ساعة / 24 ساعة.
enum ClockFormat { system, h12, h24 }

/// إعداد 12/24 ساعة، محفوظ بين التشغيلات.
///
/// نفس نمط [ThemeModeService]: قيمة واحدة بيتسمع عليها، وكل حاجة بتعرض وقت
/// بتعيد الرسم لما تتغير (الربط في app.dart).
///
/// الافتراضي **حسب الجهاز**: لو الموبايل متظبط 24 ساعة يظهر 24، ولو 12 يظهر
/// 12 — والمستخدم يقدر يثبّت واحد منهم من الإعدادات.
class TimeFormatService {
  TimeFormatService._();

  static final TimeFormatService instance = TimeFormatService._();

  static const String _key = 'clock_format';

  /// الاختيار الحالي. أي ويدجت بيسمع عليه بيتحدّث لوحده.
  final ValueNotifier<ClockFormat> format =
      ValueNotifier<ClockFormat>(ClockFormat.system);

  bool _loaded = false;

  /// بيقرا الاختيار المحفوظ مرة واحدة عند بدء التطبيق.
  Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      format.value = parse(prefs.getString(_key));
    } catch (_) {
      // مفيش تخزين (أول تشغيل أو بلجن مش جاهز): حسب الجهاز.
      format.value = ClockFormat.system;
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

  /// 'system' / 'h12' / 'h24'، وأي حاجة تانية = حسب الجهاز.
  static ClockFormat parse(String? raw) {
    switch (raw) {
      case 'h12':
        return ClockFormat.h12;
      case 'h24':
        return ClockFormat.h24;
      case 'system':
      default:
        return ClockFormat.system;
    }
  }

  static String label(ClockFormat value) {
    switch (value) {
      case ClockFormat.system:
        return 'حسب الجهاز';
      case ClockFormat.h12:
        return '12 ساعة';
      case ClockFormat.h24:
        return '24 ساعة';
    }
  }

  /// مثال جنب كل اختيار في الإعدادات عشان الفرق يبان من غير ما يقفل الشاشة.
  /// «حسب الجهاز» بياخد مثال حسب اللي الجهاز عليه دلوقتي.
  static String example(ClockFormat value, {bool systemUses24 = false}) {
    switch (value) {
      case ClockFormat.system:
        return systemUses24 ? '21:05' : '9:05 م';
      case ClockFormat.h12:
        return '9:05 م';
      case ClockFormat.h24:
        return '21:05';
    }
  }
}
