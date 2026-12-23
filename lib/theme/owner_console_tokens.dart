import 'package:flutter/material.dart';

import 'app_palette.dart';

/// توكنز لوحة تحكم المالك.
///
/// كل رقم أو نص ثابت في `lib/features/admin/` بييجي من هنا: نسبة تباين WCAG،
/// حدود الحقول التشغيلية، حدود الإطلاق التدريجي، وأطوال النصوص. الشاشة نفسها
/// مفيهاش رقم مكتوب، زي باقي الشاشات (شوف `test/design_lint_test.dart`).
///
/// القيم الاحتياطية (`fallback…`) هي نفس قيم الصف الافتراضي في
/// `supabase/patch_128_remote_config_admin.sql`. بتتستخدم بس لو الصف الحقيقي
/// ناقصه مفتاح، ومش بتتبعت للسيرفر من غير ما المالك يشوفها في الحقل.
abstract final class OwnerConsoleTokens {
  // ---------------------------------------------------------------
  // فحص التباين (WCAG 2.1 AA للنص العادي)
  // ---------------------------------------------------------------

  /// الحد الأدنى المقبول للتباين بين اللون والنص.
  static const double minContrast = 4.5;

  /// خلفية المرجع في الفحص: أسود OLED الصافي.
  ///
  /// دي أغمق خلفية في التطبيق، وبالتالي بتدي أقل نسبة تباين ممكنة للون واحد؛
  /// لون عدّى هنا بيعدّي على أي خلفية أفتح.
  static Color get contrastBackdrop => AppPalette.waOled.bg;

  /// الأكسنت الاحتياطي لما اللون اللي دخلوه يفشل الفحص: السيان الافتراضي
  /// اللي في صف `app_remote_config` (patch_128: `accent_hex` = `#00E5FF`).
  static const String fallbackAccentHex = '#00E5FF';

  /// بادئة الألفا الكاملة (#RRGGBB ← Color) من غير كتابة `Color(0x…)` في
  /// شاشة، عشان حارس التوكنز مايتكسرش.
  static const int opaqueArgb = 0xFF000000;

  // ---------------------------------------------------------------
  // حدود الحدود التشغيلية (payload.limits)
  // ---------------------------------------------------------------

  static const int maxVoiceSecMin = 10;
  static const int maxVoiceSecMax = 3600;
  static const int maxMediaMbMin = 1;
  static const int maxMediaMbMax = 200;
  static const int maxEditWindowSec = 86400;
  static const int maxDeleteWindowSec = 604800;

  /// نفس قيم patch_128 — بتتقرا بس لو المفتاح ناقص في الصف.
  static const int fallbackMaxVoiceSec = 600;
  static const int fallbackMaxMediaMb = 25;
  static const int fallbackEditWindowSec = 900;
  static const int fallbackDeleteWindowSec = 3600;

  // ---------------------------------------------------------------
  // بوابة الإصدارات (payload.version_gate)
  // ---------------------------------------------------------------

  /// سقف رقم البناء المقبول في الحقل (6 خانات) — مش سقف السيرفر، ده سقف
  /// إدخال بيمنع الرقم الغلط قبل ما يتبعت.
  static const int maxBuildCeiling = 999999;
  static const int fallbackMinBuild = 0;
  static const int fallbackLatestBuild = 0;

  // ---------------------------------------------------------------
  // الإطلاق التدريجي (payload.rollouts)
  // ---------------------------------------------------------------

  static const int rolloutMinPercent = 0;
  static const int rolloutMaxPercent = 100;

  /// 100 قسمة = خطوة 1٪ بالظبط، فالرقم المحفوظ دايمًا صحيح بين 0 و100.
  static const int rolloutDivisions = 100;
  static const int rolloutKeyMaxLength = 40;

  // ---------------------------------------------------------------
  // الإعلان (payload.announcement)
  // ---------------------------------------------------------------

  /// آخر تاريخ متاح في منتقي التاريخ: سنتين قدام.
  static const int announcementWindowYears = 2;

  /// أول تاريخ متاح: سنة لورا (عشان لو بيعيد نشر إعلان بدأ امبارح).
  static const int announcementPastYears = 1;

  static const int announcementTitleMaxLength = 80;
  static const int announcementBodyMaxLength = 400;

  // ---------------------------------------------------------------
  // سجل الأعطال (client_error_logs)
  // ---------------------------------------------------------------

  static const int errorLogsLimit = 40;

  /// سقف أي طلب قراءة للسجل — أعلى من ده مش بيتبعت للسيرفر.
  static const int errorLogsFetchLimitMax = 200;

  // ---------------------------------------------------------------
  // أطوال حقول النصوص
  // ---------------------------------------------------------------

  static const int shortTextMaxLength = 120;
  static const int longTextMaxLength = 400;
  static const int hexColorMaxLength = 7;

  /// أرقام البناء: 6 خانات + علامة. نفس سقف `maxBuildCeiling`.
  static const int numberFieldMaxLength = 7;
}
