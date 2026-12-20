import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/widgets.dart' show BuildContext, MediaQuery;


import '../utils/wa_time_format.dart';
import 'time_format_service.dart';

/// الجسر بين إعدادات التطبيق و[WaTimeFormat]: كل الشاشات بتسأل هنا، والتنسيق
/// نفسه (القواعد والصيغ) في `lib/utils/wa_time_format.dart` لوحده.
///
/// - اللغة: لغة الجهاز (عربي/إنجليزي).
/// - 12/24: من إعداد المستخدم ([TimeFormatService]) — الافتراضي 12 ساعة.
/// - الأرقام: غربية (0-9) دايمًا، زي واتساب على أندرويد في مصر.
/// - كل وقت بيتعرض بتوقيت الجهاز.
class AppTime {
  AppTime._();

  /// تثبيت اللغة في الاختبارات. `null` = لغة الجهاز الحقيقية.
  static Locale? debugLocale;

  static Locale get locale => debugLocale ?? PlatformDispatcher.instance.locale;

  /// واجهة التطبيق عربي بالكامل (نصوص عربية واتجاه RTL)، فالتنسيق عربي
  /// دايمًا: ص/م مش AM/PM حتى لو لغة الجهاز إنجليزي — وإلا الوقت الإنجليزي
  /// يطلع وسط واجهة عربية. [WaTimeFormat] نفسه بيدعم en لو التطبيق اتعرب
  /// (localization) يوم من الأيام.
  static bool get isArabic => true;

  /// إعداد الساعة في الجهاز نفسه (أندرويد/آي أو إس: 12 ولا 24).
  /// بيتحدّث من app.dart مع كل بناء من [MediaQuery.alwaysUse24HourFormat].
  static bool systemUses24 = false;

  /// بيقرا إعداد الجهاز من الشجرة. بيتنادى من builder في app.dart، فأي
  /// تغيير في إعداد الموبايل بيوصل للتطبيق من غير restart.
  static void syncFromContext(BuildContext context) {
    systemUses24 = MediaQuery.maybeOf(context)?.alwaysUse24HourFormat ?? false;
  }

  /// هل نعرض 24 ساعة دلوقتي؟ «حسب الجهاز» بياخد إعداد الموبايل، والباقي
  /// تثبيت صريح من الإعدادات.
  static bool get use24 => WaTimeFormat.resolveUse24Hour(
        _mode,
        systemUses24,
      );

  static TimeFormatMode get _mode {
    switch (TimeFormatService.instance.format.value) {
      case ClockFormat.h12:
        return TimeFormatMode.h12;
      case ClockFormat.h24:
        return TimeFormatMode.h24;
      case ClockFormat.system:
        return TimeFormatMode.system;
    }
  }

  /// الإعداد الجاهز اللي بيتستخدم في كل مكان.
  static WaTimeFormatConfig get config => WaTimeFormatConfig(
        language: isArabic ? WaLanguage.ar : WaLanguage.en,
        use24Hour: use24,
        dateOrder: DateOrder.dmy,
      );

  /// أي وقت جاي من السيرفر (UTC) بيتحوّل لتوقيت الجهاز.
  static DateTime local(DateTime at) => at.toLocal();

  /// وقت الرسالة جوه الفقاعة: «9:05 م» / «21:05» / «9:05 PM».
  static String clock(DateTime at) =>
      WaTimeFormat.formatMessageTime(at, config);

  /// فاصل الأيام: اليوم / أمس / اسم اليوم (لحد 6 أيام) / تاريخ كامل.
  static String daySeparator(DateTime at, {DateTime? now}) =>
      WaTimeFormat.formatChatDaySeparator(at, now ?? DateTime.now(), config);

  /// ختم القايمة: ساعة / أمس / اسم اليوم / تاريخ رقمي مختصر.
  static String listStamp(DateTime? at, {DateTime? now}) {
    if (at == null) return '';
    return WaTimeFormat.formatChatListTime(at, now ?? DateTime.now(), config);
  }

  /// تاريخ + وقت في سطر واحد (المحفوظات ونتايج البحث).
  static String stamp(DateTime at) =>
      '${WaTimeFormat.formatShortDate(at, config)} · '
      '${WaTimeFormat.formatMessageTime(at, config)}';

  /// تاريخ رقمي مختصر: 13/12/2026.
  static String fullDate(DateTime at) =>
      WaTimeFormat.formatShortDate(at, config);

  /// كل رقم معروض بيعدّي من هنا (شارة غير المقروء، العدادات).
  static String digits(String value) =>
      WaTimeFormat.formatDigits(value, config);

  /// المدد بتتعرض جوه اتجاه LTR (عداد المكالمة، الفويس، الفيديو)، فمش
  /// محتاجة عزل BiDi — بنشيله عشان النص يبقى رقم صافي.
  static WaTimeFormatConfig get _durationConfig =>
      config.copyWith(useBidiIsolates: false);

  /// مدة ميديا (فويس/فيديو): «0:12» و«1:02:03».
  static String mediaDuration(int seconds) => WaTimeFormat.formatCallDuration(
        Duration(seconds: seconds),
        _durationConfig,
      ) ??
      '0:00';

  static String mediaDurationOf(Duration value) =>
      mediaDuration(value.inSeconds);

  /// مدة المكالمة بعداد رقمي: «5:09» و«1:05:09».
  static String callDuration(Duration value) =>
      WaTimeFormat.formatCallDuration(value, _durationConfig) ?? '0:00';
}
