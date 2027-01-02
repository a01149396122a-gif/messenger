import 'package:flutter/material.dart';

import 'app_theme.dart';
import '../design/numerals.dart';

/// ألوان ومقاسات الحالات، في الوضعين.
///
/// ليه مش في AppTokens؟ لأن الحالات ليها لوحة مستقلة (حواف سينمائية، ألوان
/// خطر، خلفية عارض) وده التصميم اللي اتفق عليه مع المستخدم. الملف ده هو
/// المصدر الوحيد لألوان الحالات — أي شاشة في الموديول بتاخد منه بس.
@immutable
class StatusTokens extends ThemeExtension<StatusTokens> {
  const StatusTokens({
    required this.brandPrimary,
    required this.onBrandPrimary,
    required this.surfaceBg,
    required this.surfaceSheet,
    required this.surfaceDialog,
    required this.surfaceSubtle,
    required this.avatarBorder,
    required this.textPrimary,
    required this.textSecondary,
    required this.ringSeen,
    required this.dragHandle,
    required this.divider,
    required this.dangerFill,
    required this.onDangerFill,
    required this.dangerAccent,
    required this.dangerTintBg,
    required this.viewerCanvas,
    required this.storyTextOnBright,
  });

  final Color brandPrimary;
  final Color onBrandPrimary;
  final Color surfaceBg;
  final Color surfaceSheet;
  final Color surfaceDialog;
  final Color surfaceSubtle;
  final Color avatarBorder;
  final Color textPrimary;
  final Color textSecondary;
  final Color ringSeen;
  final Color dragHandle;
  final Color divider;
  final Color dangerFill;
  final Color onDangerFill;
  final Color dangerAccent;
  final Color dangerTintBg;
  final Color viewerCanvas;

  /// نص فوق صورة/فيديو ساطع (تعليق، اسم، عدّاد).
  ///
  /// غامق في الوضعين: الخلفية صورة مش ثيم، فالنص الغامق هو اللي يبان عليها.
  final Color storyTextOnBright;

  /// الحالات مش لوحة مستقلة: بتتولّد من نظام الألوان الواحد، فتغيير البريست
  /// أو الوضع بيغيّر شاشات الحالات معاه.
  factory StatusTokens.from(AppColors c, {required Brightness brightness}) {
    final isDark = brightness == Brightness.dark;
    return StatusTokens(
      brandPrimary: c.primary,
      onBrandPrimary: c.onPrimary,
      surfaceBg: c.surface,
      surfaceSheet: c.card,
      surfaceDialog: c.card,
      surfaceSubtle: c.card,
      avatarBorder: c.border,
      textPrimary: c.textPrimary,
      textSecondary: c.textSecondary,
      ringSeen: c.storyRingSeen,
      dragHandle: c.textDisabled,
      divider: c.border,
      dangerFill: c.danger,
      onDangerFill: c.onDanger,
      dangerAccent: c.danger,
      dangerTintBg: c.danger.withValues(alpha: Opacities.a12),
      // كانفاس العارض داكن في الوضعين: الهيدر والشرايط وأزرار العارض بيضا
      // (`statusMatWhite`) زي واتساب، فلو الكانفاس طلع فاتح بيختفوا.
      // الوضع الفاتح كان بياخد `c.textPrimary` — والباليتة الافتراضية
      // (`luxury`) بتعرّف textPrimary فاتح (#F1F5F6) مهما كان الوضع،
      // فالكانفاس كان بيطلع شبه أبيض والتحكم الأبيض عليه تباينه ١.٠٥:١.
      // `mediaCanvas` (#111815) ثابت مش بيتغيّر بالباليتة، فالوضع الفاتح
      // بياخده والداكن بيفضل على `shadowColor` زي ما كان بالظبط.
      viewerCanvas: isDark ? c.shadowColor : c.mediaCanvas,
      // ثابت #111B21 على الخلفيات الفاتحة للحالة النصية: الأبيض فوق
      // #FFD166 أو #7BD1A6 أو #C9A7FF بيسقط تحت تباين 4.5:1.
      storyTextOnBright: c.storyTextOnBright,
    );
  }

  static StatusTokens get light =>
      StatusTokens.from(AppTheme.emeraldLight, brightness: Brightness.light);
  static StatusTokens get dark =>
      StatusTokens.from(AppTheme.emeraldDark, brightness: Brightness.dark);
  StatusTokens copyWith({
    Color? brandPrimary,
    Color? onBrandPrimary,
    Color? surfaceBg,
    Color? surfaceSheet,
    Color? surfaceDialog,
    Color? surfaceSubtle,
    Color? avatarBorder,
    Color? textPrimary,
    Color? textSecondary,
    Color? ringSeen,
    Color? dragHandle,
    Color? divider,
    Color? dangerFill,
    Color? onDangerFill,
    Color? dangerAccent,
    Color? dangerTintBg,
    Color? viewerCanvas,
    Color? storyTextOnBright,
  }) {
    return StatusTokens(
      brandPrimary: brandPrimary ?? this.brandPrimary,
      onBrandPrimary: onBrandPrimary ?? this.onBrandPrimary,
      surfaceBg: surfaceBg ?? this.surfaceBg,
      surfaceSheet: surfaceSheet ?? this.surfaceSheet,
      surfaceDialog: surfaceDialog ?? this.surfaceDialog,
      surfaceSubtle: surfaceSubtle ?? this.surfaceSubtle,
      avatarBorder: avatarBorder ?? this.avatarBorder,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      ringSeen: ringSeen ?? this.ringSeen,
      dragHandle: dragHandle ?? this.dragHandle,
      divider: divider ?? this.divider,
      dangerFill: dangerFill ?? this.dangerFill,
      onDangerFill: onDangerFill ?? this.onDangerFill,
      dangerAccent: dangerAccent ?? this.dangerAccent,
      dangerTintBg: dangerTintBg ?? this.dangerTintBg,
      viewerCanvas: viewerCanvas ?? this.viewerCanvas,
      storyTextOnBright: storyTextOnBright ?? this.storyTextOnBright,
    );
  }

  @override
  StatusTokens lerp(ThemeExtension<StatusTokens>? other, double t) {
    if (other is! StatusTokens) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return StatusTokens(
      brandPrimary: mix(brandPrimary, other.brandPrimary),
      onBrandPrimary: mix(onBrandPrimary, other.onBrandPrimary),
      surfaceBg: mix(surfaceBg, other.surfaceBg),
      surfaceSheet: mix(surfaceSheet, other.surfaceSheet),
      surfaceDialog: mix(surfaceDialog, other.surfaceDialog),
      surfaceSubtle: mix(surfaceSubtle, other.surfaceSubtle),
      avatarBorder: mix(avatarBorder, other.avatarBorder),
      textPrimary: mix(textPrimary, other.textPrimary),
      textSecondary: mix(textSecondary, other.textSecondary),
      ringSeen: mix(ringSeen, other.ringSeen),
      dragHandle: mix(dragHandle, other.dragHandle),
      divider: mix(divider, other.divider),
      dangerFill: mix(dangerFill, other.dangerFill),
      onDangerFill: mix(onDangerFill, other.onDangerFill),
      dangerAccent: mix(dangerAccent, other.dangerAccent),
      dangerTintBg: mix(dangerTintBg, other.dangerTintBg),
      viewerCanvas: mix(viewerCanvas, other.viewerCanvas),
      storyTextOnBright: mix(storyTextOnBright, other.storyTextOnBright),
    );
  }
}

/// توكنز الحالات حسب وضع الشاشة الحالي.
///
/// مش بنضيفها لـ ThemeData.extensions عشان مالمسش ملفات الثيم المشتركة —
/// النتيجة نفسها: مصدر واحد للألوان، والوضع بيتحدد من brightness.
StatusTokens statusTokensOf(BuildContext context) => StatusTokens.from(
      context.colors,
      brightness: Theme.of(context).brightness,
    );

/// خلفيات الحالة النصية الثمانية (HEX المعتمد).
///
/// كلها تحقق تباين ≥ 6.3:1 مع النص الأبيض على اللون الثابت، و≥ 4.6:1 عند
/// أفتح نقطة في التدرّج الإشعاعي (فوق حد 4.5:1 المطلوب للنص). الأول هو
/// الافتراضي، والرقمين مقفولين في `test/theme/token_contract_test.dart`.
const List<int> statusBackgroundColors = <int>[
  0xFF0F4C33, // أخضر غابي (افتراضي)
  0xFF182124, // أسود فحمي
  0xFF263238, // رمادي أزرق داكن
  0xFF0D5CA6, // أزرق
  0xFF6D28D9, // بنفسجي
  0xFFB01E28, // أحمر قرمزي
  0xFF9E4200, // برتقالي محروق
  0xFF55606E, // رمادي صخري
];

/// ألوان الحالة اللي محتاجة حد ظاهر على الخلفيات الغامقة.
const Set<int> statusDarkBackgrounds = <int>{0xFF182124, 0xFF263238};

/// تدرّج إشعاعي فوق لون الحالة: أفتح 8% في المركز وأغمق 18% عند الأطراف.
///
/// بيكسر الجمود البصري للون الواحد، وبيخلي الحالة النصية تبان «شاشة» مش
/// مستطيل لون.
Gradient statusBackgroundGradient(Color color) {
  final hsl = HSLColor.fromColor(color);
  final center = hsl
      .withLightness((hsl.lightness + 0.08).clamp(0.0, 1.0))
      .withSaturation((hsl.saturation - 0.05).clamp(0.0, 1.0))
      .toColor();
  final edge =
      hsl.withLightness((hsl.lightness - 0.18).clamp(0.0, 1.0)).toColor();
  return RadialGradient(
    center: Alignment.center,
    radius: 0.9,
    colors: <Color>[center, color, edge],
    stops: const <double>[0.0, 0.55, 1.0],
  );
}

/// مقاس خط الحالة النصية حسب طولها.
///
/// النص القصير يبقى كبير جدًا (زي ستوري)، والطويل ينزل لحد 15sp عشان
/// يفضل مقروء من غير ما يتقطع.
TextStyle statusTextStyleFor(int length) {
  if (length <= 20) {
    return const TextStyle(
        fontSize: 36, height: 1.35, fontWeight: FontWeight.w700);
  }
  if (length <= 60) {
    return const TextStyle(
        fontSize: 28, height: 1.40, fontWeight: FontWeight.w600);
  }
  if (length <= 160) {
    return const TextStyle(
        fontSize: 22, height: 1.45, fontWeight: FontWeight.w500);
  }
  if (length <= 350) {
    return const TextStyle(
        fontSize: 18, height: 1.50, fontWeight: FontWeight.w500);
  }
  return const TextStyle(
      fontSize: 15, height: 1.55, fontWeight: FontWeight.w400);
}

/// «قبل 15 د · متبقي 23 س» — العمر والمتبقي في سطر واحد.
String statusTimeLabel({
  required DateTime createdAt,
  required DateTime expiresAt,
  required DateTime now,
}) {
  final age = now.difference(createdAt);
  final left = expiresAt.difference(now);
  final ageText = age.inMinutes < 1
      ? 'الآن'
      : age.inMinutes < 60
          ? 'قبل ${Ar.number(age.inMinutes)} د'
          : 'قبل ${Ar.number(age.inHours)} س';
  final leftText = left.isNegative
      ? 'انتهت'
      : left.inHours >= 1
          ? 'متبقي ${Ar.number(left.inHours)} س'
          : 'متبقي ${Ar.number(left.inMinutes)} د';
  return '$ageText · $leftText';
}

/// وقت الحالة بالساعة زي «9:42 م» — الوقت الحقيقي، مش نص نسبي.
String statusClockLabel(DateTime time) {
  final hour24 = time.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  // الدقايق لازم تتحوّل عربي-هندي زي الساعة: قبل كده كانت «٩:42 م»
  // (ساعة عربي ودقايق لاتيني) وده اللي التست بيمسكه.
  final minute = Ar.number(time.minute).padLeft(2, Ar.number(0));
  final suffix = hour24 < 12 ? 'ص' : 'م';
  return '${Ar.number(hour12)}:$minute $suffix';
}

// ---------------------------------------------------------------------------
// قيم بصرية للحالات. الحارس `test/design_lint_test.dart` بيمنع القيم
// المثبتة بره ملفات الإعداد، فكل ألوان/خطوط/مدد شاشات الحالات بتتعرف هنا
// مرة واحدة وبتتقرا بالاسم من الشاشات.
// ---------------------------------------------------------------------------

const Color statusInk00000000 = Color(0x00000000);
const Color statusInk29FFFFFF = Color(0x29FFFFFF);
const Color statusInk33000000 = Color(0x33000000);
const Color statusInk33FFFFFF = Color(0x33FFFFFF);
const Color statusInk4DFFFFFF = Color(0x4DFFFFFF);
const Color statusInk66FFFFFF = Color(0x66FFFFFF);
const Color statusInk6BFFFFFF = Color(0x6BFFFFFF);
const Color statusInk73000000 = Color(0x73000000);
const Color statusInk80000000 = Color(0x80000000);
const Color statusInk99000000 = Color(0x99000000);
const Color statusInkA6000000 = Color(0xA6000000);
const Color statusInkB3000000 = Color(0xB3000000);
const Color statusInkB3FFFFFF = Color(0xB3FFFFFF);
const Color statusInkFF111815 = Color(0xFF111815);
const Color statusInkFF121815 = Color(0xFF121815);
const Color statusInkFF1A0707 = Color(0xFF1A0707);
const Color statusInkFF1A1200 = Color(0xFF1A1200);
const Color statusInkFF1D2823 = Color(0xFF1D2823);
const Color statusInkFF3D4F47 = Color(0xFF3D4F47);
const Color statusInkFF525D57 = Color(0xFF525D57);
const Color statusInkFF6E7D76 = Color(0xFF6E7D76);
const Color statusInkFFA8B5AE = Color(0xFFA8B5AE);
const Color statusInkFFE5ECE8 = Color(0xFFE5ECE8);
const Color statusInkFFF0F5F2 = Color(0xFFF0F5F2);
const Color statusInkFFFF7B7B = Color(0xFFFF7B7B);
const Color statusInkFFFFB3B3 = Color(0xFFFFB3B3);
const Color statusInkFFFFD166 = Color(0xFFFFD166);

const Color statusMatBlack = Color(0xFF000000);

const Color statusMatWhite = Color(0xFFFFFFFF);
const Color statusMatWhite54 = Color(0x8AFFFFFF);
const Color statusMatWhite70 = Color(0xB3FFFFFF);

const double statusFont9 = 9;
const double statusFont12 = 12;
const double statusFont13 = 13;
const double statusFont14 = 14;
const double statusFont15 = 15;
const double statusFont16 = 16;
const double statusFont18 = 18;
const double statusFont24 = 24;

const Duration statusDur150ms = Duration(milliseconds: 150);
const Duration statusDur1500ms = Duration(milliseconds: 1500);
const Duration statusDur2500ms = Duration(milliseconds: 2500);
const Duration statusDur2s = Duration(seconds: 2);
const Duration statusDur3s = Duration(seconds: 3);
const Duration statusDur4s = Duration(seconds: 4);
const Duration statusDur5s = Duration(seconds: 5);
const Duration statusDur7s = Duration(seconds: 7);

/// نص عدد المشاهدين بالعربي الصح: «مشاهد واحد»، «مشاهدان»، «4 مشاهدين»، «15 مشاهد».
String statusViewersLabel(int? count) {
  if (count == null) return 'المشاهدون';
  if (count <= 0) return 'لا مشاهدات بعد';
  if (count == 1) return 'مشاهدة واحدة';
  if (count == 2) return 'مشاهدان';
  if (count <= 10) return '${Ar.number(count)} مشاهدين';
  return '${Ar.number(count)} مشاهد';
}

/// أقصى مدة نستنى فيها لينك القراءة قبل ما نقول للمستخدم إن التحميل فشل.
const Duration statusReadTimeout = Duration(seconds: 10);

/// سقف زمني لنشر حالة نصية (مفيش رفع ملف): بعد كده بنقول للمستخدم إنها
/// فشلت بدل ما يفضل مستني.
const Duration statusPublishTimeout = Duration(seconds: 45);

/// أقصى مدة فيديو الحالة: ٩٠٬٠٠٠ms (٩٠ ثانية) — سقف واتساب أندرويد.
/// قيد السيرفر في `supabase/patch_185_status_duration_90s.sql` (قبل كده
/// ٦٠٬٠٠٠ في patch_037). الرقمين لازم يتغيّرا مع بعض.
const int statusVideoMaxMs = 90000;

/// مدة عرض فيديو الحالة لما الداتابيز مفيهاش `duration_ms` (صف قديم، أو ملف
/// مش MP4 فمقدرناش نقرا مده): بنستخدم أطول مدة مسموحة بدل ٥ ثواني، عشان
/// الفيديو ما يتقفلش وهو لسه شغال. العارض بيصحّحها لو المشغل عرف المدة.
const Duration statusVideoFallbackDuration =
    Duration(milliseconds: statusVideoMaxMs);

/// رسالة الفيديو الأطول من الحد — نص واحد تستخدمه شاشة النشر في كل مكان.
String get statusVideoTooLongMessage =>
    'الفيديو أطول من ${Ar.number(statusVideoMaxMs ~/ 1000)} ثانية — اختار مقطع أقصر';

/// «1:05» — مدة بالملي ثانية على شكل دقايق:ثواني.
///
/// قبل كده النص كان بيتكتب `0:${(ms / 1000)}` ففيديو ٦٠ ثانية كان بيطلع
/// «0:60».
String statusDurationLabel(int ms) {
  final totalSeconds = (ms / 1000).round();
  final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
  final minutes = totalSeconds ~/ 60;
  // أرقام عربية زي باقي التطبيق (`Ar.clock` بيستخدم نفس الشكل).
  return Ar.digits('$minutes:$seconds');
}

/// سقف زمني لنشر حالة فيها ملف، بيتحسب من حجم الملف مش رقم ثابت.
///
/// ٤٥ ثانية كفاية للخطوات الإدارية (توقيع لينك الرفع + التحقق + حفظ الصف)،
/// وبعدها وقت الرفع نفسه على أرضية ٩٦ ك.ب/ث — أبطأ من أي شبكة موبايل
/// واقعية تقريبًا. الفيديو ١٥٠ ميجا بياخد ~٢٧ دقيقة على الأرضية دي، وعشان
/// كده السقف الأقصى ٣٠ دقيقة. الرقم الثابت القديم (٤٥ ثانية للكل) كان
/// بيخلّي أي فيديو معقول يفشل عند المستخدم.
Duration statusPublishTimeoutFor(int bytes) {
  const int uploadFloorBytesPerSecond = 96 * 1024;
  const Duration overhead = statusPublishTimeout;
  const Duration cap = Duration(minutes: 30);
  if (bytes <= 0) return overhead;
  final uploadSeconds = (bytes / uploadFloorBytesPerSecond).ceil();
  final total = Duration(seconds: overhead.inSeconds + uploadSeconds);
  return total > cap ? cap : total;
}

const Color statusInkFF000000 = Color(0xFF000000);

/// سقف عرض نص الحالة وحقل الرد.
///
/// الغرض إن النص يلف جوه الشاشة مهما كان الأب (Row أو سكرول أفقي بيدّي عرض
/// غير محدود). لو مفيش مقاس شاشة معروف (بيئة اختبار) بنسيب العرض زي ما هو
/// بدل ما نبعت قيد سالب.
double statusWrapCap(BuildContext context) {
  final width = MediaQuery.maybeSizeOf(context)?.width ?? 0;
  if (width <= 56) return double.infinity;
  return width - 56;
}

/// مقاسات حلقة الحالة في الشريط.
///
/// من المرجع: الأفاتار ٥٦ (usman18 `status_row.xml` وGetStream
/// `WhatsAppStatus.kt` الاتنين ٥٦)، الحلقة ٣، والفراغ حوالين الصورة ٢،
/// والحشو حوالين الحلقة ١٢.
abstract final class StatusRingTokens {
  static const double size = 56;
  static const double ringWidth = 3;
  static const double ringGap = 2;

  /// حشو الشريط حوالين الحلقة.
  static const double trayPad = 12;

  /// ارتفاع خانة الحالة الواحدة في الشريط.
  ///
  /// الـAPK بيدي `status_tile_layout` layout_height = 160dp (والعرض 90dp
  /// من 0x7f0710a6)، لكن الـ١٦٠ دي فيها ~٧١dp فراغ ميت: المحتوى الحقيقي
  /// حلقة ٥٦ + فراغ ٦ + الاسم (سطرين × ١٦) = ٩٤. الشريط كله كان ١٨٠ مع
  /// الحشو، ودلوقتي ١١٦، والفرق راح لقايمة المحادثات.
  static const double tileHeight = 96;

  /// أقل ارتفاع مفيد للخانة: الحلقة (٥٦) + الاسم تحتها (سطرين) = ٩٤.
  ///
  /// الشريط بيقعد جوه قايمة المحادثات، وعلى شاشة قصيرة كان الـ١٦٠ بياكل
  /// كل مساحة القايمة. تحت الحد ده الشريط بيتشال خالص بدل ما يبقى شريط
  /// مقصوص.
  static const double minTileHeight = 96;

  /// أقصى ارتفاع للخانة في الوضع المضغوط (شاشة قصيرة).
  ///
  /// بقى نفس [tileHeight]: الخانة بقت بمقاس محتواها، فمفيش فراغ تتقلّص فيه.
  /// الوضع المضغوط بيفضل يفيد في حاجة واحدة — إنه بيشيل عنوان الشريط.
  static const double compactTileHeight = 96;
}
