import 'package:flutter/material.dart';

/// كل قيم التصميم في مكان واحد.
///
/// عايز تغيّر لون، مسافة، حواف، أو مدة حركة؟ عدّل هنا بس. أي شاشة أو
/// ودجت بتاخد من هنا، ومفيش لون أو مقاس مكتوب جوه شاشة.
///
/// الاتجاه العام بقى نظام التصميم الجديد: أخضر هادئ كلون علامة، سطوح رمادية
/// مخضرة (نهاري) وليلية متدرجة (ليلي). القيم دي هي نفس قيم [AppTokens] في
/// app_theme.dart — اللي بيتغير في مكان واحد بيتغير في التطبيق كله.
///
/// الملف ده دلوقتي طبقة توافق للشاشات اللي لسه ما اتنقلتش على الثيم الجديد
/// (كل شاشة بتتنقل بتشيل استخداماتها من هنا).
class Tokens {
  Tokens._();

  // ================= لوحة الوضع الغامق (الافتراضي) =================

  /// خلفية الشاشة — أسود خالص عشان بيكسلات OLED تنطفي.
  static const Color canvas = Color(0xFF0B1012);
  static const Color surface1 = Color(0xFF12191C);
  static const Color surface2 = Color(0xFF303C43);
  static const Color surface3 = Color(0xFF222D33);
  static const Color pinnedRow = Color(0xFF0D1418);
  static const Color coreButton = Color(0xFF12191C);

  static const Color borderSubtle = Color(0xFF5A666D);
  static const Color borderCyanDim = Color(0xFF384952);

  static const Color accentCyan = Color(0xFF25B87B);
  static const Color accentCyanSoft = Color(0x2425B87B);
  static const Color accentCyanSurface = Color(0xFF164634);
  static const Color accentCyanBorder = Color(0x733ED29A);

  static const Color accentCrimson = Color(0xFFF06464);
  static const Color accentCrimsonSoft = Color(0x24F06464);
  static const Color accentCrimsonGlow = Color(0x59F06464);

  static const Color textPrimary = Color(0xFFE9EEF0);
  static const Color textUnreadPreview = Color(0xFFDDE5E9);
  static const Color textSecondary = Color(0xFF9AA6AC);
  static const Color textMuted = Color(0xFF88939A);
  static const Color textMutedReadable = Color(0xFF7C8A90);

  static const Color tickSent = Color(0xFF93C4B0);
  static const Color tickDelivered = Color(0xFFA9D3C2);
  static const Color tickRead = Color(0xFF4FB6FF);

  static const Color success = Color(0xFF22C55E);
  static const Color warning = Color(0xFFF59E0B);

  // تدرّج النواة السينمائية (فاتح → غامق)
  static const Color coreCyan = Color(0xFF25B87B);
  static const Color coreTeal = Color(0xFF123326);
  static const Color coreDeep = Color(0xFF0B1012);

  // ================= لوحة الوضع الفاتح =================

  static const Color lightCanvas = Color(0xFFF4F5F3);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFE2E6E1);
  static const Color lightText = Color(0xFF111618);
  static const Color lightTextMuted = Color(0xFF566166);
  static const Color lightBubbleMine = Color(0xFFD4F3DF);
  static const Color lightBubbleOther = Color(0xFFFFFFFF);

  // ================= مسافات (شبكة 4) =================

  static const double s2 = 2;
  static const double s4 = 4;
  static const double s6 = 6;
  static const double s8 = 8;
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s16 = 16;
  static const double s20 = 20;
  static const double s24 = 24;
  static const double s32 = 32;

  /// هامش الشاشة الأفقي
  static const double screenMargin = 16;

  /// أقل مساحة لمس مريحة
  static const double touchTarget = 48;

  // ================= حواف =================

  static const double rBubble = 16;
  static const double rBubbleTail = 4;
  static const double rComposer = 24;
  static const double rCard = 16;
  static const double rSheet = 24;
  static const double rDialog = 16;
  static const double rPill = 999;
  static const double rBadge = 999;
  static const double rImage = 8;
  static const double rField = 12;

  // ================= مدد الحركة =================

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration coreRing = Duration(seconds: 18);
  static const Duration corePulse = Duration(seconds: 3);
  static const Duration breachWave = Duration(milliseconds: 1400);

  // ================= الخط =================

  // مفيش عائلة مخصصة: التطبيق بياخد خط النظام زي واتساب، فمفيش ملفات
  // خط في الـAPK ومفيش اختلاف في الشكل بين الأجهزة.
  static const String? fontFamily = null;

  // ================= سلّم الأحجام =================

  /// كل مستوى فيه letterSpacing صفر و leadingDistribution.even:
  /// الأول عشان وصلات الحروف العربية ما تتقطعش، والتاني عشان الحروف
  /// تتوسّط عموديًا جوه الأزرار والـ Chips والشارات.

  static const TextLeadingDistribution _even = TextLeadingDistribution.even;

  static const TextStyle displayName = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    height: 1.45,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.44,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: textPrimary,
    height: 1.53,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.53,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.5,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.36,
    letterSpacing: 0,
    leadingDistribution: _even,
  );

  /// زرار أساسي: نص غامق على لون العلامة.
  static const TextStyle onAccent = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    color: canvas,
    height: 1.43,
    letterSpacing: 0,
    leadingDistribution: _even,
  );
}
