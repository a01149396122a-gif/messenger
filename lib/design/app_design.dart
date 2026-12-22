import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../data/models/chat_wallpaper.dart';
import '../theme/app_theme.dart';
import '../theme/design_tokens.dart';

/// ============================================================================
/// ملف الإعداد الوحيد لكل حاجة بصرية في التطبيق.
///
/// المصمم بيمسك الملف ده وبس: اسم التطبيق، اللوجو، الأيقونات، الألوان، الخطوط،
/// المقاسات، الاستدارات، الظلال، مدة ومنحنى كل حركة، وجودة الصور.
/// مفيش منطق تطبيق هنا، ومفيش شاشة بتقرا قيمة بصرية من غير الملف ده.
/// ============================================================================

/// هوية التطبيق: الاسم واللوجو.
@immutable
class AppBranding {
  const AppBranding({
    required this.appName,
    required this.tagline,
    this.logoAsset,
    required this.logoIcon,
  });

  /// الاسم اللي بيظهر في شريط المهام وفي عناوين الشاشات.
  final String appName;

  /// السطر الصغير تحت الاسم في شاشة الدخول.
  final String tagline;

  /// مسار اللوجو جوه assets (مثال: 'assets/branding/logo.png').
  /// سيبها null لو لسه مفيش لوجو، وساعتها بيترسم [logoIcon].
  final String? logoAsset;

  /// الأيقونة البديلة لما مفيش لوجو.
  final IconData logoIcon;
}

/// إعدادات الصور: الجودة والمقاسات اللي التطبيق بيبعت بيها الصور.
@immutable
class AppImageSettings {
  const AppImageSettings({
    required this.messageImageWidth,
    required this.compressionQuality,
    required this.avatarWidth,
    required this.bubbleMaxWidthFraction,
    required this.wallpaperMaxWidth,
    required this.wallpaperQuality,
  });

  /// أقصى عرض للصورة اللي بتتبعت في الشات.
  final int messageImageWidth;

  /// جودة ضغط الصور (1..100).
  final int compressionQuality;

  /// أعرض صورة الأفاتار.
  final int avatarWidth;

  /// أقصى عرض للفقاعة كنسبة من عرض الشاشة.
  final double bubbleMaxWidthFraction;

  /// أقصى عرض لصورة خلفية الشات.
  final int wallpaperMaxWidth;

  /// جودة صورة خلفية الشات (1..100).
  final int wallpaperQuality;
}

/// حزمة تصميم كاملة: بريست واحد = كل القيم البصرية.
@immutable
class AppDesign {
  const AppDesign({
    required this.id,
    required this.branding,
    required this.light,
    required this.dark,
    required this.typography,
    required this.spacing,
    required this.radii,
    required this.shadows,
    required this.sizes,
    required this.motion,
    required this.images,
    this.motionEnabled = true,
  });

  final String id;
  final AppBranding branding;

  /// لوحة الوضع النهاري.
  final AppColors light;

  /// لوحة الوضع الغامق.
  final AppColors dark;

  /// اللوحة المناسبة لوضع الإضاءة.
  AppColors colorsFor(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
  final AppTypography typography;
  final AppSpacing spacing;
  final AppRadii radii;
  final AppShadows shadows;
  final AppSizes sizes;
  final AppMotion motion;
  final AppImageSettings images;

  /// لو false كل الحركات بتبقى صفر من مكان واحد.
  ///
  /// ده **المفتاح الوحيد** لقفل الحركة في التطبيق: لما يبقى false بتبقى كل
  /// المدد صفر، كل المنحنيات linear، ومفيش أي أنيميشن متكرر في الخلفية
  /// (الشاشات بتسأل [motionLocked] قبل ما تشغّل أي لوب).
  final bool motionEnabled;

  /// الحركة الفعلية: لو الحركة مقفولة بترجع صفر.
  AppMotion get effectiveMotion =>
      motionEnabled ? motion : AppMotion.disabled;

  /// الحركة مقفولة؟ الشاشات بتقرا القيمة دي قبل أي أنيميشن متكرر.
  bool get motionLocked => !motionEnabled;

  AppDesign copyWith({
    String? id,
    AppBranding? branding,
    AppColors? light,
    AppColors? dark,
    AppTypography? typography,
    AppSpacing? spacing,
    AppRadii? radii,
    AppShadows? shadows,
    AppSizes? sizes,
    AppMotion? motion,
    AppImageSettings? images,
    bool? motionEnabled,
  }) {
    return AppDesign(
      id: id ?? this.id,
      branding: branding ?? this.branding,
      light: light ?? this.light,
      dark: dark ?? this.dark,
      typography: typography ?? this.typography,
      spacing: spacing ?? this.spacing,
      radii: radii ?? this.radii,
      shadows: shadows ?? this.shadows,
      sizes: sizes ?? this.sizes,
      motion: motion ?? this.motion,
      images: images ?? this.images,
      motionEnabled: motionEnabled ?? this.motionEnabled,
    );
  }
}

/// الهوية الافتراضية للتطبيق.
const AppBranding appBranding = AppBranding(
  appName: 'رسايل',
  tagline: 'محادثة بينك وبين أصحابك',
  logoAsset: 'assets/brand/logo.png',
  logoIcon: Icons.chat_bubble_rounded,
);

/// ألوان دوائر الحروف الأولى في الأفاتار. اللون بيتحسب من الاسم نفسه،
/// فالفهرس ثابت لكل اسم على كل الأجهزة.

/// خلفيات فاتحة (خمسة) — دي مش اللي محرّر الحالة بيقراها: المحرّر بيقرا
/// `statusBackgroundColors` الثمانية الغامقة في `theme/status_tokens.dart`.
/// أي نص فوق الألوان الفاتحة دي لازم يكون `StatusTokens.storyTextOnBright`
/// (غامق)، مش أبيض — الأبيض عليها بينزل لحد 1.4:1.
const List<Color> appStatusBackgrounds = <Color>[
  Color(0xFFFF7B7B),
  Color(0xFFFFD166),
  Color(0xFF7BD1A6),
  Color(0xFF8AB6FF),
  Color(0xFFC9A7FF),
];

/// جودة الصور الافتراضية.
const AppImageSettings appImageSettings = AppImageSettings(
  messageImageWidth: 1080,
  compressionQuality: 65,
  avatarWidth: 512,
  bubbleMaxWidthFraction: 0.78,
  wallpaperMaxWidth: 1600,
  wallpaperQuality: 80,
);

/// خلفيات المحادثة الجاهزة — بيانات، مش مرسومة جوه أي ويدجت.
/// الشيت بيقرا من هنا، فأي خلفية جديدة بتتضاف في السطر ده بس.
/// ٩ بريستات بالظبط عشان تترص ٣×٣ في شاشة الإعدادات من غير صف مقطوع.
const List<ChatWallpaper> appWallpaperPresetsLight = <ChatWallpaper>[
    ChatWallpaper(kind: WallpaperKind.inherit),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#EFEAE2'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#E7F0EC'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#F3EDE4'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#EAF1F6'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#F6F1E7'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#EFEAE2', colorB: '#DCE9E2'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#EAF1F6', colorB: '#F6F1E7'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#EFEAE2'),
];

const List<ChatWallpaper> appWallpaperPresetsDark = <ChatWallpaper>[
    ChatWallpaper(kind: WallpaperKind.inherit),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0B0E11'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#101820'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#141018'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#0E1A14'),
    ChatWallpaper(kind: WallpaperKind.solid, colorA: '#1A1410'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#0B0E11', colorB: '#072229'),
    ChatWallpaper(kind: WallpaperKind.gradient, colorA: '#101820', colorB: '#1A1410'),
    ChatWallpaper(kind: WallpaperKind.doodle, colorA: '#0B0E11'),
];

/// كل البريستات المتاحة. المصمم بيضيف بريست جديد هنا بس.
final Map<String, AppDesign> appDesigns = <String, AppDesign>{
  'emerald': AppDesign(
    id: 'emerald',
    branding: appBranding,
    light: AppTheme.emeraldLight,
    dark: AppTheme.emeraldDark,
    typography: AppTypography.standard(),
    spacing: AppSpacing.base,
    radii: AppRadii.base,
    shadows: AppShadows.fromColor(AppTheme.emeraldLight.shadowColor,
        isDark: false, accentGold: AppTheme.emeraldLight.accentGold),
    sizes: AppSizes.base,
    motion: AppMotion.base,
    images: appImageSettings,
  ),
  'ocean': AppDesign(
    id: 'ocean',
    branding: appBranding,
    light: AppTheme.oceanLight,
    dark: AppTheme.oceanDark,
    typography: AppTypography.standard(),
    spacing: AppSpacing.base,
    radii: AppRadii.base,
    shadows: AppShadows.fromColor(AppTheme.oceanLight.shadowColor,
        isDark: false, accentGold: AppTheme.oceanLight.accentGold),
    sizes: AppSizes.base,
    motion: AppMotion.base,
    images: appImageSettings,
  ),
};

/// التصميم الشغّال دلوقتي. تغييره من هنا بيغيّر التطبيق كله.
final ValueNotifier<AppDesign> activeDesign =
    ValueNotifier<AppDesign>(appDesigns['emerald']!);

/// الحركة الشغّالة دلوقتي (من غير ما تحتاج تبص جوه الثيم).
AppMotion get activeMotion => activeDesign.value.effectiveMotion;

/// مفتاح قفل الحركة الشغّال دلوقتي — قراءة واحدة لأي شاشة عايزة تشغّل لوب.
bool get motionLocked => activeDesign.value.motionLocked;

/// بيقفل/بيفتح الحركة كلها من مكان واحد.
void setMotionEnabled(bool enabled) {
  if (activeDesign.value.motionEnabled == enabled) return;
  activeDesign.value = activeDesign.value.copyWith(motionEnabled: enabled);
}

/// اللوجو: صورة من assets لو موجودة، وإلا الأيقونة.
class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 40,
    this.color,
    this.branding = appBranding,
  });

  final double size;
  final Color? color;
  final AppBranding branding;

  @override
  Widget build(BuildContext context) {
    final asset = branding.logoAsset;
    if (asset != null && asset.isNotEmpty) {
      // الأصل 1024×1024 وبيتعرض 26–64 بكسل: بنفكّه بحجم العرض الفعلي
      // (منطقي × كثافة الشاشة) بدل ما نفك الأصل كامل في الذاكرة لكل نسخة.
      final ratio = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
      final pixels = (size * ratio).round();
      return Image.asset(
        asset,
        width: size,
        height: size,
        // الويب ماينفعش معاه cacheWidth: بيجبر فك الصورة بطريقة
        // بتضر الأداء والتوافق (نفس التحذير اللي في cached_media_image).
        cacheWidth: (!kIsWeb && pixels > 0) ? pixels : null,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stack) =>
            Icon(branding.logoIcon, size: size, color: color),
      );
    }
    return Icon(branding.logoIcon, size: size, color: color);
  }
}
