import 'package:flutter/material.dart';

/// كل قيم التصميم في مكان واحد.
///
/// عايز تغيّر لون، مسافة، حواف، أو مدة حركة؟ عدّل هنا بس. أي شاشة أو
/// ودجت بتاخد من هنا، ومفيش لون أو مقاس مكتوب جوه شاشة.
///
/// الاتجاه العام: أسود OLED + سماوي + قرمزي، وده الافتراضي (الوضع الغامق).
/// الوضع الفاتح موجود كبديل بسيط ومقروء.
class Tokens {
  Tokens._();

  // ================= لوحة الوضع الغامق (الافتراضي) =================

  /// خلفية الشاشة — أسود خالص عشان بيكسلات OLED تنطفي.
  static const Color canvas = Color(0xFF000000);
  static const Color surface1 = Color(0xFF0A0D10);
  static const Color surface2 = Color(0xFF11161B);
  static const Color surface3 = Color(0xFF182028);
  static const Color pinnedRow = Color(0xFF070B0F);
  static const Color coreButton = Color(0xFF060D12);

  static const Color borderSubtle = Color(0xFF1C2630);
  static const Color borderCyanDim = Color(0xFF005B6A);

  static const Color accentCyan = Color(0xFF00E5FF);
  static const Color accentCyanSoft = Color(0x2400E5FF);
  static const Color accentCyanSurface = Color(0xFF072229);
  static const Color accentCyanBorder = Color(0x5200E5FF);

  static const Color accentCrimson = Color(0xFFFF1744);
  static const Color accentCrimsonSoft = Color(0x24FF1744);
  static const Color accentCrimsonGlow = Color(0x59FF1744);

  static const Color textPrimary = Color(0xFFF0F6FC);
  static const Color textUnreadPreview = Color(0xFFDCE5EF);
  static const Color textSecondary = Color(0xFF8B9BB0);
  static const Color textMuted = Color(0xFF5A6B80);
  static const Color textMutedReadable = Color(0xFF73869C);

  static const Color tickSent = Color(0xFF8B9BB0);
  static const Color tickDelivered = Color(0xFFB8C7D9);
  static const Color tickRead = Color(0xFF00E5FF);

  static const Color success = Color(0xFF00E676);
  static const Color warning = Color(0xFFFFB300);

  // تدرّج النواة السينمائية (فاتح → غامق)
  static const Color coreCyan = Color(0xFF00E5FF);
  static const Color coreTeal = Color(0xFF005C6B);
  static const Color coreDeep = Color(0xFF00141A);

  // ================= لوحة الوضع الفاتح =================

  static const Color lightCanvas = Color(0xFFF7F9FB);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightBorder = Color(0xFFDDE3EA);
  static const Color lightText = Color(0xFF10181F);
  static const Color lightTextMuted = Color(0xFF5D6B7A);
  static const Color lightBubbleMine = Color(0xFFD6F7FF);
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
  static const double rComposer = 22;
  static const double rCard = 12;
  static const double rSheet = 16;
  static const double rDialog = 16;
  static const double rPill = 8;
  static const double rBadge = 6;
  static const double rImage = 12;
  static const double rField = 12;

  // ================= مدد الحركة =================

  static const Duration fast = Duration(milliseconds: 160);
  static const Duration medium = Duration(milliseconds: 250);
  static const Duration coreRing = Duration(seconds: 18);
  static const Duration corePulse = Duration(seconds: 3);
  static const Duration breachWave = Duration(milliseconds: 1400);

  // ================= الخط =================

  /// اسم العائلة لازم يطابق اللي في pubspec.yaml.
  static const String fontFamily = 'IBMPlexSansArabic';

  // ================= سلّم الأحجام =================

  static const TextStyle displayName = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    color: textPrimary,
    height: 1.3,
  );

  static const TextStyle screenTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.3,
  );

  static const TextStyle body = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w400,
    color: textPrimary,
    height: 1.45,
  );

  static const TextStyle bodyStrong = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w600,
    color: textPrimary,
    height: 1.45,
  );

  static const TextStyle label = TextStyle(
    fontFamily: fontFamily,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: textSecondary,
    height: 1.4,
  );

  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w400,
    color: textSecondary,
    height: 1.35,
  );

  /// زرار أساسي: نص غامق على سماوي (تباين عالي).
  static const TextStyle onAccent = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: canvas,
    height: 1.3,
  );
}
