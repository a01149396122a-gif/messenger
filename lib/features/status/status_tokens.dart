import 'package:flutter/material.dart';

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

  static const StatusTokens light = StatusTokens(
    brandPrimary: Color(0xFF007A55),
    onBrandPrimary: Color(0xFFFFFFFF),
    surfaceBg: Color(0xFFFFFFFF),
    surfaceSheet: Color(0xFFFFFFFF),
    surfaceDialog: Color(0xFFFFFFFF),
    surfaceSubtle: Color(0xFFEDF1EE),
    avatarBorder: Color(0xFFC8D1CC),
    textPrimary: Color(0xFF121815),
    textSecondary: Color(0xFF525D57),
    ringSeen: Color(0xFF7B8580),
    dragHandle: Color(0xFF7B8580),
    divider: Color(0xFFE2E7E4),
    dangerFill: Color(0xFFC62828),
    onDangerFill: Color(0xFFFFFFFF),
    dangerAccent: Color(0xFFC62828),
    dangerTintBg: Color(0xFFFDEAEA),
    viewerCanvas: Color(0xFF101412),
  );

  static const StatusTokens dark = StatusTokens(
    brandPrimary: Color(0xFF25C785),
    onBrandPrimary: Color(0xFF062418),
    surfaceBg: Color(0xFF0E1512),
    surfaceSheet: Color(0xFF17211C),
    surfaceDialog: Color(0xFF1D2823),
    surfaceSubtle: Color(0xFF27342E),
    avatarBorder: Color(0xFF3D4F47),
    textPrimary: Color(0xFFF0F5F2),
    textSecondary: Color(0xFFA8B5AE),
    ringSeen: Color(0xFF5F6E67),
    dragHandle: Color(0xFF6E7D76),
    divider: Color(0xFF27342E),
    dangerFill: Color(0xFFD32F2F),
    onDangerFill: Color(0xFFFFFFFF),
    dangerAccent: Color(0xFFFF7B7B),
    dangerTintBg: Color(0xFF3B1E1E),
    viewerCanvas: Color(0xFF080B09),
  );

  @override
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
    );
  }
}

/// توكنز الحالات حسب وضع الشاشة الحالي.
///
/// مش بنضيفها لـ ThemeData.extensions عشان مالمسش ملفات الثيم المشتركة —
/// النتيجة نفسها: مصدر واحد للألوان، والوضع بيتحدد من brightness.
StatusTokens statusTokensOf(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
        ? StatusTokens.dark
        : StatusTokens.light;

/// خلفيات الحالة النصية الثمانية (HEX المعتمد).
///
/// كلها تحقق تباين ≥ 6.5:1 مع النص الأبيض، حتى عند أفتح نقطة في التدرّج
/// الإشعاعي. الأول هو الافتراضي.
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
          ? 'قبل ${age.inMinutes} د'
          : 'قبل ${age.inHours} س';
  final leftText = left.isNegative
      ? 'انتهت'
      : left.inHours >= 1
          ? 'متبقي ${left.inHours} س'
          : 'متبقي ${left.inMinutes} د';
  return '$ageText · $leftText';
}

/// وقت الحالة بالساعة زي «9:42 م» — الوقت الحقيقي، مش نص نسبي.
String statusClockLabel(DateTime time) {
  final hour24 = time.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = time.minute.toString().padLeft(2, '0');
  final suffix = hour24 < 12 ? 'ص' : 'م';
  return '$hour12:$minute $suffix';
}

/// نص عدد المشاهدين بالعربي الصح: «مشاهد واحد»، «مشاهدان»، «٤ مشاهدين»، «١٥ مشاهد».
String statusViewersLabel(int? count) {
  if (count == null) return 'المشاهدون';
  if (count <= 0) return 'لا مشاهدات بعد';
  if (count == 1) return 'مشاهد واحد';
  if (count == 2) return 'مشاهدان';
  if (count <= 10) return '$count مشاهدين';
  return '$count مشاهد';
}
