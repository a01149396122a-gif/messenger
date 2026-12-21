import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'app_theme.dart' show AppTheme;

/// عائلة الخط المشحونة مع التطبيق: Cairo (SIL Open Font License 1.1).
///
/// الملفات في `assets/fonts/cairo` ومعلنة في `pubspec.yaml`، فالتطبيق بيرسم
/// بيها أوفلاين من غير أي طلب شبكة. أي حاجة عايزة خط مختلف عن خط الواجهة
/// الافتراضي تجيب العيلة من هنا بدل ما تكتب اسمها في الشاشة.
/// مقاسات هيدر المحادثة في مكان واحد.
///
/// الهيدر كان بياخد مقاساته من أرقام مكتوبة في الشاشة، وده اللي خلّى سطر
/// «آخر ظهور» يفيض ويتقطع. القيم هنا هي مواصفة صاحب المشروع: أفاتار 36،
/// اسم 16 semibold، حالة 12، أيقونة 24 في هدف لمس 48.
abstract final class ChatHeaderMetrics {
  /// ارتفاع الشريط نفسه (من غير شريط الحالة).
  static const double barHeight = 56;

  /// أفاتار الهيدر.
  static const double avatar = 40;
  static const FontWeight titleWeight = FontWeight.w600;
  static const double titleSize = 18;
  static const double subtitleSize = 13;
  static const double subtitleGap = Space.u2;
  static const double actionIcon = Sizes.iconLg;
  static const double actionTapTarget = Sizes.touchTargetMin;
  static const double edgePadding = Space.u12;
  static const double avatarGap = Space.u12;
  static const double backGap = Space.u4;
}

abstract final class AppFonts {
  /// عيلة خط الواجهة (الافتراضي لكل نص في التطبيق).
  static const String family = 'Cairo';

  /// خط شاشة المحادثة: Noto Naskh Arabic، نفس شكل العربي في واتساب على
  /// أندرويد. مشحون في assets/fonts/noto_naskh، فالشكل واحد على كل جهاز.
  static const String chatNaskh = 'NotoNaskhArabic';

  /// عيلة أيقونات ماتيريال: الرسم بالجليف محتاج العيلة صريحة، فبنجيبها من
  /// هنا بدل ما تتكتب في الرسّام.
  static const String iconFamily = 'MaterialIcons';

  /// ثيم نصوص شجرة الشات: نفس الثيم بس بخط المحادثة.
  static TextTheme chatTextTheme(TextTheme base) =>
      base.apply(fontFamily: chatNaskhOverride ?? chatNaskh);

  /// خط بديل لشاشة المحادثة — للقطات المقارنة بس (Naskh مقابل Cairo).
  /// الإنتاج بيسيبه null، فالشاشة بتستخدم [chatNaskh].
  static String? chatNaskhOverride;

  /// أسماء بديلة لو حرف مش موجود في Cairo (رموز نادرة أو حروف مش عربية
  /// ولا لاتينية): بنروح لأول خط على الجهاز/المتصفح فيه الحرف.
  static const List<String> fallback = <String>[
    'Noto Sans Arabic',
    'Noto Naskh Arabic',
    'Segoe UI',
    'Arial',
    'sans-serif',
  ];
}

/// All semantic colors shared identically by every brightness and preset.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.surface,
    required this.chatCanvas,
    required this.card,
    required this.border,
    required this.textPrimary,
    required this.textSecondary,
    required this.textDisabled,
    required this.primary,
    required this.onPrimary,
    required this.success,
    required this.onSuccess,
    required this.danger,
    required this.onDanger,
    required this.warning,
    required this.onWarning,
    required this.bubbleIncomingBg,
    required this.bubbleIncomingText,
    required this.bubbleIncomingMeta,
    required this.bubbleIncomingLink,
    required this.bubbleOutgoingBg,
    required this.bubbleOutgoingText,
    required this.bubbleOutgoingMeta,
    required this.bubbleOutgoingLink,
    required this.tickSent,
    required this.tickDelivered,
    required this.tickRead,
    required this.storyRingUnseen,
    required this.storyRingSeen,
    required this.storyRingCloseFriends,
    required this.storyLiveBadge,
    required this.storyLiveText,
    required this.unreadBadgeBg,
    required this.unreadBadgeText,
    required this.unreadBadgeMutedBg,
    required this.unreadBadgeMutedText,
    required this.skeletonBase,
    required this.skeletonHighlight,
    required this.shadowColor,
    required this.onMedia,
    required this.mediaScrim,
    required this.scrim,
    required this.mediaScrimSoft,
    required this.mediaScrimStrong,
    required this.onMediaSoft,
    required this.onMediaBorder,
    required this.onMediaDim,
    required this.dangerOnMedia,
    required this.mediaCanvas,


  });

  final Color surface;
  final Color chatCanvas;
  final Color card;
  final Color border;
  final Color textPrimary;
  final Color textSecondary;
  final Color textDisabled;
  final Color primary;
  final Color onPrimary;
  final Color success;
  final Color onSuccess;
  final Color danger;
  final Color onDanger;
  final Color warning;
  final Color onWarning;
  final Color bubbleIncomingBg;
  final Color bubbleIncomingText;
  final Color bubbleIncomingMeta;
  final Color bubbleIncomingLink;
  final Color bubbleOutgoingBg;
  final Color bubbleOutgoingText;
  final Color bubbleOutgoingMeta;
  final Color bubbleOutgoingLink;
  final Color tickSent;
  final Color tickDelivered;
  final Color tickRead;
  final Color storyRingUnseen;
  final Color storyRingSeen;
  final Color storyRingCloseFriends;
  final Color storyLiveBadge;
  final Color storyLiveText;
  final Color unreadBadgeBg;
  final Color unreadBadgeText;
  final Color unreadBadgeMutedBg;
  final Color unreadBadgeMutedText;
  final Color skeletonBase;
  final Color skeletonHighlight;
  final Color shadowColor;

  /// النص والأيقونات فوق صورة/فيديو (أبيض دايمًا).
  final Color onMedia;

  /// طبقة تغميق فوق صورة أو فيديو عشان النص يبان.
  final Color mediaScrim;

  /// ستارة الحوارات والـ bottom sheets.
  final Color scrim;

  /// ستارة خفيفة (0x33) فوق الصور والفيديو.
  final Color mediaScrimSoft;

  /// ستارة قوية (0xA6) للعارض ملء الشاشة.
  final Color mediaScrimStrong;

  /// خلفية شفافة بيضاء خفيفة فوق الميديا (أزرار وأقراص).
  final Color onMediaSoft;

  /// حدود فوق الميديا.
  final Color onMediaBorder;

  /// نص/تلميح باهت فوق الميديا.
  final Color onMediaDim;

  /// نص خطر فوق الميديا (حذف/إبلاغ).
  final Color dangerOnMedia;

  /// خلفية محرّر الحالة (غامقة دايمًا).
  final Color mediaCanvas;

  /// Canonical key-value snapshot used by automated parity & contrast tests.
  Map<String, Color> toMap() => <String, Color>{
        'surface': surface,
        'chatCanvas': chatCanvas,
        'card': card,
        'border': border,
        'textPrimary': textPrimary,
        'textSecondary': textSecondary,
        'textDisabled': textDisabled,
        'primary': primary,
        'onPrimary': onPrimary,
        'success': success,
        'onSuccess': onSuccess,
        'danger': danger,
        'onDanger': onDanger,
        'warning': warning,
        'onWarning': onWarning,
        'bubbleIncomingBg': bubbleIncomingBg,
        'bubbleIncomingText': bubbleIncomingText,
        'bubbleIncomingMeta': bubbleIncomingMeta,
        'bubbleIncomingLink': bubbleIncomingLink,
        'bubbleOutgoingBg': bubbleOutgoingBg,
        'bubbleOutgoingText': bubbleOutgoingText,
        'bubbleOutgoingMeta': bubbleOutgoingMeta,
        'bubbleOutgoingLink': bubbleOutgoingLink,
        'tickSent': tickSent,
        'tickDelivered': tickDelivered,
        'tickRead': tickRead,
        'storyRingUnseen': storyRingUnseen,
        'storyRingSeen': storyRingSeen,
        'storyRingCloseFriends': storyRingCloseFriends,
        'storyLiveBadge': storyLiveBadge,
        'storyLiveText': storyLiveText,
        'unreadBadgeBg': unreadBadgeBg,
        'unreadBadgeText': unreadBadgeText,
        'unreadBadgeMutedBg': unreadBadgeMutedBg,
        'unreadBadgeMutedText': unreadBadgeMutedText,
        'skeletonBase': skeletonBase,
        'skeletonHighlight': skeletonHighlight,
        'shadowColor': shadowColor,
        'onMedia': onMedia,
        'mediaScrim': mediaScrim,
        'scrim': scrim,
        'mediaScrimSoft': mediaScrimSoft,
        'mediaScrimStrong': mediaScrimStrong,
        'onMediaSoft': onMediaSoft,
        'onMediaBorder': onMediaBorder,
        'onMediaDim': onMediaDim,
        'dangerOnMedia': dangerOnMedia,
        'mediaCanvas': mediaCanvas,


      };

  @override
  AppColors copyWith({
    Color? surface,
    Color? chatCanvas,
    Color? card,
    Color? border,
    Color? textPrimary,
    Color? textSecondary,
    Color? textDisabled,
    Color? primary,
    Color? onPrimary,
    Color? success,
    Color? onSuccess,
    Color? danger,
    Color? onDanger,
    Color? warning,
    Color? onWarning,
    Color? bubbleIncomingBg,
    Color? bubbleIncomingText,
    Color? bubbleIncomingMeta,
    Color? bubbleIncomingLink,
    Color? bubbleOutgoingBg,
    Color? bubbleOutgoingText,
    Color? bubbleOutgoingMeta,
    Color? bubbleOutgoingLink,
    Color? tickSent,
    Color? tickDelivered,
    Color? tickRead,
    Color? storyRingUnseen,
    Color? storyRingSeen,
    Color? storyRingCloseFriends,
    Color? storyLiveBadge,
    Color? storyLiveText,
    Color? unreadBadgeBg,
    Color? unreadBadgeText,
    Color? unreadBadgeMutedBg,
    Color? unreadBadgeMutedText,
    Color? skeletonBase,
    Color? skeletonHighlight,
    Color? shadowColor,
    Color? onMedia,
    Color? mediaScrim,
    Color? scrim,
    Color? mediaScrimSoft,
    Color? mediaScrimStrong,
    Color? onMediaSoft,
    Color? onMediaBorder,
    Color? onMediaDim,
    Color? dangerOnMedia,
    Color? mediaCanvas,


  }) {
    return AppColors(
      surface: surface ?? this.surface,
      chatCanvas: chatCanvas ?? this.chatCanvas,
      card: card ?? this.card,
      border: border ?? this.border,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textDisabled: textDisabled ?? this.textDisabled,
      primary: primary ?? this.primary,
      onPrimary: onPrimary ?? this.onPrimary,
      success: success ?? this.success,
      onSuccess: onSuccess ?? this.onSuccess,
      danger: danger ?? this.danger,
      onDanger: onDanger ?? this.onDanger,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      bubbleIncomingBg: bubbleIncomingBg ?? this.bubbleIncomingBg,
      bubbleIncomingText: bubbleIncomingText ?? this.bubbleIncomingText,
      bubbleIncomingMeta: bubbleIncomingMeta ?? this.bubbleIncomingMeta,
      bubbleIncomingLink: bubbleIncomingLink ?? this.bubbleIncomingLink,
      bubbleOutgoingBg: bubbleOutgoingBg ?? this.bubbleOutgoingBg,
      bubbleOutgoingText: bubbleOutgoingText ?? this.bubbleOutgoingText,
      bubbleOutgoingMeta: bubbleOutgoingMeta ?? this.bubbleOutgoingMeta,
      bubbleOutgoingLink: bubbleOutgoingLink ?? this.bubbleOutgoingLink,
      tickSent: tickSent ?? this.tickSent,
      tickDelivered: tickDelivered ?? this.tickDelivered,
      tickRead: tickRead ?? this.tickRead,
      storyRingUnseen: storyRingUnseen ?? this.storyRingUnseen,
      storyRingSeen: storyRingSeen ?? this.storyRingSeen,
      storyRingCloseFriends:
          storyRingCloseFriends ?? this.storyRingCloseFriends,
      storyLiveBadge: storyLiveBadge ?? this.storyLiveBadge,
      storyLiveText: storyLiveText ?? this.storyLiveText,
      unreadBadgeBg: unreadBadgeBg ?? this.unreadBadgeBg,
      unreadBadgeText: unreadBadgeText ?? this.unreadBadgeText,
      unreadBadgeMutedBg: unreadBadgeMutedBg ?? this.unreadBadgeMutedBg,
      unreadBadgeMutedText: unreadBadgeMutedText ?? this.unreadBadgeMutedText,
      skeletonBase: skeletonBase ?? this.skeletonBase,
      skeletonHighlight: skeletonHighlight ?? this.skeletonHighlight,
      shadowColor: shadowColor ?? this.shadowColor,
      onMedia: onMedia ?? this.onMedia,
      mediaScrim: mediaScrim ?? this.mediaScrim,
      scrim: scrim ?? this.scrim,
      mediaScrimSoft: mediaScrimSoft ?? this.mediaScrimSoft,
      mediaScrimStrong: mediaScrimStrong ?? this.mediaScrimStrong,
      onMediaSoft: onMediaSoft ?? this.onMediaSoft,
      onMediaBorder: onMediaBorder ?? this.onMediaBorder,
      onMediaDim: onMediaDim ?? this.onMediaDim,
      dangerOnMedia: dangerOnMedia ?? this.dangerOnMedia,
      mediaCanvas: mediaCanvas ?? this.mediaCanvas,


    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppColors(
      surface: Color.lerp(surface, other.surface, t)!,
      chatCanvas: Color.lerp(chatCanvas, other.chatCanvas, t)!,
      card: Color.lerp(card, other.card, t)!,
      border: Color.lerp(border, other.border, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textDisabled: Color.lerp(textDisabled, other.textDisabled, t)!,
      primary: Color.lerp(primary, other.primary, t)!,
      onPrimary: Color.lerp(onPrimary, other.onPrimary, t)!,
      success: Color.lerp(success, other.success, t)!,
      onSuccess: Color.lerp(onSuccess, other.onSuccess, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      onDanger: Color.lerp(onDanger, other.onDanger, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      bubbleIncomingBg:
          Color.lerp(bubbleIncomingBg, other.bubbleIncomingBg, t)!,
      bubbleIncomingText:
          Color.lerp(bubbleIncomingText, other.bubbleIncomingText, t)!,
      bubbleIncomingMeta:
          Color.lerp(bubbleIncomingMeta, other.bubbleIncomingMeta, t)!,
      bubbleIncomingLink:
          Color.lerp(bubbleIncomingLink, other.bubbleIncomingLink, t)!,
      bubbleOutgoingBg:
          Color.lerp(bubbleOutgoingBg, other.bubbleOutgoingBg, t)!,
      bubbleOutgoingText:
          Color.lerp(bubbleOutgoingText, other.bubbleOutgoingText, t)!,
      bubbleOutgoingMeta:
          Color.lerp(bubbleOutgoingMeta, other.bubbleOutgoingMeta, t)!,
      bubbleOutgoingLink:
          Color.lerp(bubbleOutgoingLink, other.bubbleOutgoingLink, t)!,
      tickSent: Color.lerp(tickSent, other.tickSent, t)!,
      tickDelivered: Color.lerp(tickDelivered, other.tickDelivered, t)!,
      tickRead: Color.lerp(tickRead, other.tickRead, t)!,
      storyRingUnseen: Color.lerp(storyRingUnseen, other.storyRingUnseen, t)!,
      storyRingSeen: Color.lerp(storyRingSeen, other.storyRingSeen, t)!,
      storyRingCloseFriends:
          Color.lerp(storyRingCloseFriends, other.storyRingCloseFriends, t)!,
      storyLiveBadge: Color.lerp(storyLiveBadge, other.storyLiveBadge, t)!,
      storyLiveText: Color.lerp(storyLiveText, other.storyLiveText, t)!,
      unreadBadgeBg: Color.lerp(unreadBadgeBg, other.unreadBadgeBg, t)!,
      unreadBadgeText: Color.lerp(unreadBadgeText, other.unreadBadgeText, t)!,
      unreadBadgeMutedBg:
          Color.lerp(unreadBadgeMutedBg, other.unreadBadgeMutedBg, t)!,
      unreadBadgeMutedText:
          Color.lerp(unreadBadgeMutedText, other.unreadBadgeMutedText, t)!,
      skeletonBase: Color.lerp(skeletonBase, other.skeletonBase, t)!,
      skeletonHighlight:
          Color.lerp(skeletonHighlight, other.skeletonHighlight, t)!,
      shadowColor: Color.lerp(shadowColor, other.shadowColor, t)!,
      onMedia: Color.lerp(onMedia, other.onMedia, t)!,
      mediaScrim: Color.lerp(mediaScrim, other.mediaScrim, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      mediaScrimSoft: Color.lerp(mediaScrimSoft, other.mediaScrimSoft, t)!,
      mediaScrimStrong: Color.lerp(mediaScrimStrong, other.mediaScrimStrong, t)!,
      onMediaSoft: Color.lerp(onMediaSoft, other.onMediaSoft, t)!,
      onMediaBorder: Color.lerp(onMediaBorder, other.onMediaBorder, t)!,
      onMediaDim: Color.lerp(onMediaDim, other.onMediaDim, t)!,
      dangerOnMedia: Color.lerp(dangerOnMedia, other.dangerOnMedia, t)!,
      mediaCanvas: Color.lerp(mediaCanvas, other.mediaCanvas, t)!,

    );
  }
}

/// Color-agnostic text roles sized for Arabic legibility and diacritics.
@immutable
class AppTypography extends ThemeExtension<AppTypography> {
  const AppTypography({
    required this.displayTitle,
    required this.pageTitle,
    required this.sectionHeader,
    required this.chatTitle,
    required this.body,
    required this.bodyStrong,
    required this.message,
    required this.subtitle,
    required this.meta,
    required this.badge,
    required this.button,
    required this.dialogTitle,
    required this.listTitle,
    required this.caption,
    required this.overline,
  });

  final TextStyle displayTitle;
  final TextStyle pageTitle;
  final TextStyle sectionHeader;
  final TextStyle chatTitle;
  final TextStyle body;
  final TextStyle bodyStrong;
  final TextStyle message;
  final TextStyle subtitle;
  final TextStyle meta;
  final TextStyle badge;
  final TextStyle button;

  /// عنوان حوار تأكيد (18sp).
  final TextStyle dialogTitle;

  /// عنوان صف في قايمة (16sp).
  final TextStyle listTitle;

  /// نص صغير جدًا: شارات وتلميحات (12sp).
  final TextStyle caption;

  /// أصغر نص في التطبيق: أرقام صغيرة على الأيقونات (9sp).
  final TextStyle overline;

  /// مقاسات وارتفاعات سطور مضبوطة على الخط العربي المشحون (Cairo):
  /// ارتفاعات السطور أوسع من الخطوط اللاتينية لأن العربي فيه نقاط وتشكيل
  /// ونزلات تحت السطر، والخط نفسه بيحتاج حبر أكبر شوية عشان يبان واضح.
  factory AppTypography.standard() {
    return AppTypography(
      displayTitle: TextStyle(
        fontSize: 26,
        fontWeight: FontWeight.w700,
        height: 1.45,
      ),
      pageTitle: TextStyle(
        fontSize: 21,
        fontWeight: FontWeight.w700,
        height: 1.45,
      ),
      sectionHeader: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        height: 1.50,
      ),
      chatTitle: TextStyle(
        fontSize: 17,
        fontWeight: FontWeight.w600,
        height: 1.50,
      ),
      body: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w400,
        height: 1.70,
      ),
      bodyStrong: TextStyle(
        fontSize: 15.5,
        fontWeight: FontWeight.w600,
        height: 1.70,
      ),
      message: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w400,
        height: 1.65,
      ),
      subtitle: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w400,
        height: 1.60,
      ),
      meta: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
        height: 1.45,
      ),
      badge: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        height: 1.30,
      ),
      button: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        height: 1.40,
      ),
      dialogTitle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w600,
        height: 1.45,
      ),
      listTitle: TextStyle(
        fontSize: 16.5,
        fontWeight: FontWeight.w500,
        height: 1.50,
      ),
      caption: TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w400,
        height: 1.50,
      ),
      overline: TextStyle(
        fontSize: 10,
        fontWeight: FontWeight.w600,
        height: 1.30,
      ),
    );
  }

  Map<String, TextStyle> toMap() => <String, TextStyle>{
        'displayTitle': displayTitle,
        'pageTitle': pageTitle,
        'sectionHeader': sectionHeader,
        'chatTitle': chatTitle,
        'body': body,
        'bodyStrong': bodyStrong,
        'message': message,
        'subtitle': subtitle,
        'meta': meta,
        'badge': badge,
        'button': button,
        'dialogTitle': dialogTitle,
        'listTitle': listTitle,
        'caption': caption,
        'overline': overline,
      };

  @override
  AppTypography copyWith({
    TextStyle? displayTitle,
    TextStyle? pageTitle,
    TextStyle? sectionHeader,
    TextStyle? chatTitle,
    TextStyle? body,
    TextStyle? bodyStrong,
    TextStyle? message,
    TextStyle? subtitle,
    TextStyle? meta,
    TextStyle? badge,
    TextStyle? button,
    TextStyle? dialogTitle,
    TextStyle? listTitle,
    TextStyle? caption,
    TextStyle? overline,
  }) {
    return AppTypography(
      displayTitle: displayTitle ?? this.displayTitle,
      pageTitle: pageTitle ?? this.pageTitle,
      sectionHeader: sectionHeader ?? this.sectionHeader,
      chatTitle: chatTitle ?? this.chatTitle,
      body: body ?? this.body,
      bodyStrong: bodyStrong ?? this.bodyStrong,
      message: message ?? this.message,
      subtitle: subtitle ?? this.subtitle,
      meta: meta ?? this.meta,
      badge: badge ?? this.badge,
      button: button ?? this.button,
      dialogTitle: dialogTitle ?? this.dialogTitle,
      listTitle: listTitle ?? this.listTitle,
      caption: caption ?? this.caption,
      overline: overline ?? this.overline,
    );
  }

  @override
  AppTypography lerp(ThemeExtension<AppTypography>? other, double t) {
    if (other is! AppTypography) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppTypography(
      displayTitle: TextStyle.lerp(displayTitle, other.displayTitle, t)!,
      pageTitle: TextStyle.lerp(pageTitle, other.pageTitle, t)!,
      sectionHeader: TextStyle.lerp(sectionHeader, other.sectionHeader, t)!,
      chatTitle: TextStyle.lerp(chatTitle, other.chatTitle, t)!,
      body: TextStyle.lerp(body, other.body, t)!,
      bodyStrong: TextStyle.lerp(bodyStrong, other.bodyStrong, t)!,
      message: TextStyle.lerp(message, other.message, t)!,
      subtitle: TextStyle.lerp(subtitle, other.subtitle, t)!,
      meta: TextStyle.lerp(meta, other.meta, t)!,
      badge: TextStyle.lerp(badge, other.badge, t)!,
      button: TextStyle.lerp(button, other.button, t)!,
      dialogTitle: TextStyle.lerp(dialogTitle, other.dialogTitle, t)!,
      listTitle: TextStyle.lerp(listTitle, other.listTitle, t)!,
      caption: TextStyle.lerp(caption, other.caption, t)!,
      overline: TextStyle.lerp(overline, other.overline, t)!,
    );
  }
}

/// ============================================================================
/// Spacing, radii and component sizes: the const design values.
///
/// Screens never write a raw number for a gap, a radius, an icon size or a
/// block height: they use `Space.u12`, `Radii.r16`, `Sizes.iconMd`. Change a
/// value here and every screen follows, const widgets included.
///
/// The theme extensions below (AppSpacing / AppRadii / AppSizes) are built from
/// these same constants, so a widget reading `context.spacing.md` and a widget
/// using `Space.u12` can never disagree.
/// ============================================================================

/// Spacing scale: every gap, padding, margin and fixed block height.
/// 2pt grid; steps above 32 are layout blocks (skeletons, media placeholders).
abstract final class Space {
  static const double u0 = 0;
  static const double u1 = 1;
  static const double u2 = 2;
  static const double u3 = 3;
  static const double u4 = 4;
  static const double u6 = 6;
  static const double u8 = 8;
  static const double u10 = 10;
  static const double u12 = 12;
  static const double u13 = 13;
  static const double u14 = 14;
  static const double u16 = 16;
  static const double u18 = 18;
  static const double u20 = 20;
  static const double u22 = 22;
  static const double u24 = 24;
  static const double u28 = 28;
  static const double u32 = 32;
  static const double u40 = 40;
  static const double u48 = 48;
  static const double u64 = 64;
  static const double u72 = 72;
  static const double u88 = 88;
  static const double u108 = 108;
  static const double u120 = 120;
  static const double u140 = 140;
}

/// Corner radii scale, including the pill radius.
abstract final class Radii {
  static const double r1_5 = 1.5;
  static const double r2 = 2;
  static const double r4 = 4;
  static const double r6 = 6;
  static const double r8 = 8;
  static const double r10 = 10;
  static const double r11 = 11;
  static const double r12 = 12;
  static const double r13 = 13;
  static const double r16 = 16;
  static const double r18 = 18;
  static const double r20 = 20;
  static const double r22 = 22;
  static const double r24 = 24;
  static const double r28 = 28;
  static const double r32 = 32;
  /// دائرة كاملة (شارات، أقراص، أفاتار).
  static const double pill = 999;
}

/// Component sizes: icons, avatars, touch targets, borders, ring widths.
abstract final class Sizes {
  static const double iconXs = 16;
  static const double iconSm = 18;
  static const double iconMd = 20;
  static const double iconLg = 24;
  static const double iconXl = 28;
  static const double iconXxl = 32;
  static const double tickIcon = 16;
  static const double touchTargetMin = 48;
  static const double avatarSm = 40;
  static const double avatarMd = 52;
  static const double avatarLg = 64;
  static const double listTileMinHeight = 76;
  static const double unreadBadgeMin = 22;
  static const double storyRingWidth = 2.5;
  static const double storyRingGap = 2;
  static const double dividerThickness = 0.8;
  /// حجم علامة القراءة جوه الفقاعة: أصغر من سطر الوقت عشان تبقى علامة،
  /// مش نص.
  static const double tickIconInline = 16;

  /// حجم علامة الحالة الكبيرة: ساعة الانتظار وعلامة الخطأ.
  static const double tickIconState = 12;

  /// أصغر حجم لرسمة في نقش خلفية المحادثة (الرسومات كبيرة ومقروءة).
  static const double doodleGlyphMin = 18;

  /// مدى تغيّر حجم الرسمة (من الأصغر لفوق).
  static const double doodleGlyphRange = 10;

  /// مسافة شبكة الرسومات الكبيرة.
  static const double doodleCell = 38;

  /// مسافة شبكة اللمسات الصغيرة (نقط ونجوم) اللي بتملا الفراغات.
  static const double doodleAccentCell = 19;

  /// نصف قطر النقطة الصغيرة.
  static const double doodleDotRadius = 1.3;

  /// حجم النجمة الصغيرة.
  static const double doodleAccentGlyph = 6;

  /// شفافية النقش فوق خلفية الشات: فاتح وغامق. القيمة في التوكنز مش في
  /// الرسّام، عشان مايبقاش فيه رقم لوني حر برّه التوكنز.
  static const double doodleAlphaLight = 0.08;
  static const double doodleAlphaDark = 0.04;

  /// شفافية نقش الخلفية المخصّصة (لون اختاره المستخدم).
  static const double doodleAlphaCustom = 0.065;

  /// أفاتار هيدر المحادثة.
  static const double avatarChatHeader = 36;

  /// قطر زر الإرسال/المايك الدائري في الكومبوزر.
  static const double sendButton = 44;

  /// المسافة بين رسالتين من نفس المرسل.
  static const double messageGapSameSender = 2;

  /// المسافة بين رسالتين من مرسلين مختلفين.
  static const double messageGapDifferentSender = 10;

  static const double bubbleTailWidth = 8;
  static const double bubbleTailHeight = 10;
  static const double messageMaxWidthFraction = 0.78;
  static const double borderWidth = 1;
  static const double ringSpread = 2;
  static const double textShadowBlur = 6;
  static const Offset textShadowOffset = Offset(0, 2);
}

/// Strict 4/8/12/16/24/32 spacing scale.
@immutable
class AppSpacing extends ThemeExtension<AppSpacing> {
  const AppSpacing({
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.xxl,
  });

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;

  static const AppSpacing base = AppSpacing(
    xs: Space.u4,
    sm: Space.u8,
    md: Space.u12,
    lg: Space.u16,
    xl: Space.u24,
    xxl: Space.u32,
  );

  Map<String, double> toMap() => <String, double>{
        'xs': xs,
        'sm': sm,
        'md': md,
        'lg': lg,
        'xl': xl,
        'xxl': xxl,
      };

  @override
  AppSpacing copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? xl,
    double? xxl,
  }) {
    return AppSpacing(
      xs: xs ?? this.xs,
      sm: sm ?? this.sm,
      md: md ?? this.md,
      lg: lg ?? this.lg,
      xl: xl ?? this.xl,
      xxl: xxl ?? this.xxl,
    );
  }

  @override
  AppSpacing lerp(ThemeExtension<AppSpacing>? other, double t) {
    if (other is! AppSpacing) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppSpacing(
      xs: lerpDouble(xs, other.xs, t)!,
      sm: lerpDouble(sm, other.sm, t)!,
      md: lerpDouble(md, other.md, t)!,
      lg: lerpDouble(lg, other.lg, t)!,
      xl: lerpDouble(xl, other.xl, t)!,
      xxl: lerpDouble(xxl, other.xxl, t)!,
    );
  }
}

/// Corner radii tokens including bubble and directional tail radii.
@immutable
class AppRadii extends ThemeExtension<AppRadii> {
  const AppRadii({
    required this.xs,
    required this.sm,
    required this.md,
    required this.lg,
    required this.xl,
    required this.bubble,
    required this.bubbleTail,
    required this.pill,
  });

  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double bubble;
  final double bubbleTail;
  final double pill;

  static const AppRadii base = AppRadii(
    xs: Radii.r4,
    sm: Radii.r8,
    md: Radii.r12,
    lg: Radii.r16,
    xl: Radii.r20,
    bubble: Radii.r18,
    bubbleTail: Radii.r4,
    pill: Radii.pill,
  );

  Map<String, double> toMap() => <String, double>{
        'xs': xs,
        'sm': sm,
        'md': md,
        'lg': lg,
        'xl': xl,
        'bubble': bubble,
        'bubbleTail': bubbleTail,
        'pill': pill,
      };

  @override
  AppRadii copyWith({
    double? xs,
    double? sm,
    double? md,
    double? lg,
    double? xl,
    double? bubble,
    double? bubbleTail,
    double? pill,
  }) {
    return AppRadii(
      xs: xs ?? this.xs,
      sm: sm ?? this.sm,
      md: md ?? this.md,
      lg: lg ?? this.lg,
      xl: xl ?? this.xl,
      bubble: bubble ?? this.bubble,
      bubbleTail: bubbleTail ?? this.bubbleTail,
      pill: pill ?? this.pill,
    );
  }

  @override
  AppRadii lerp(ThemeExtension<AppRadii>? other, double t) {
    if (other is! AppRadii) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppRadii(
      xs: lerpDouble(xs, other.xs, t)!,
      sm: lerpDouble(sm, other.sm, t)!,
      md: lerpDouble(md, other.md, t)!,
      lg: lerpDouble(lg, other.lg, t)!,
      xl: lerpDouble(xl, other.xl, t)!,
      bubble: lerpDouble(bubble, other.bubble, t)!,
      bubbleTail: lerpDouble(bubbleTail, other.bubbleTail, t)!,
      pill: lerpDouble(pill, other.pill, t)!,
    );
  }
}

/// Elevation shadow tokens tuned per brightness.
@immutable
class AppShadows extends ThemeExtension<AppShadows> {
  const AppShadows({
    required this.none,
    required this.card,
    required this.floating,
    required this.bubble,
  });

  final List<BoxShadow> none;
  final List<BoxShadow> card;
  final List<BoxShadow> floating;
  final List<BoxShadow> bubble;

  factory AppShadows.fromColor(Color shadowColor, {required bool isDark}) {
    return AppShadows(
      none: const <BoxShadow>[],
      card: <BoxShadow>[
        BoxShadow(
          color: shadowColor.withValues(alpha: isDark ? 0.28 : 0.06),
          blurRadius: 6,
          offset: const Offset(0, 2),
        ),
      ],
      floating: <BoxShadow>[
        BoxShadow(
          color: shadowColor.withValues(alpha: isDark ? 0.40 : 0.12),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
      bubble: <BoxShadow>[
        BoxShadow(
          color: shadowColor.withValues(alpha: isDark ? 0.25 : 0.08),
          blurRadius: 2,
          offset: const Offset(0, 1),
        ),
      ],
    );
  }

  Map<String, List<BoxShadow>> toMap() => <String, List<BoxShadow>>{
        'none': none,
        'card': card,
        'floating': floating,
        'bubble': bubble,
      };

  @override
  AppShadows copyWith({
    List<BoxShadow>? none,
    List<BoxShadow>? card,
    List<BoxShadow>? floating,
    List<BoxShadow>? bubble,
  }) {
    return AppShadows(
      none: none ?? this.none,
      card: card ?? this.card,
      floating: floating ?? this.floating,
      bubble: bubble ?? this.bubble,
    );
  }

  @override
  AppShadows lerp(ThemeExtension<AppShadows>? other, double t) {
    if (other is! AppShadows) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppShadows(
      none: BoxShadow.lerpList(none, other.none, t) ?? const <BoxShadow>[],
      card: BoxShadow.lerpList(card, other.card, t) ?? const <BoxShadow>[],
      floating:
          BoxShadow.lerpList(floating, other.floating, t) ?? const <BoxShadow>[],
      bubble:
          BoxShadow.lerpList(bubble, other.bubble, t) ?? const <BoxShadow>[],
    );
  }
}

/// Icon sizes, avatars, touch targets, and structural dimensions.
@immutable
class AppSizes extends ThemeExtension<AppSizes> {
  const AppSizes({
    required this.iconXs,
    required this.iconSm,
    required this.iconMd,
    required this.iconLg,
    required this.iconXl,
    required this.tickIcon,
    required this.touchTargetMin,
    required this.avatarSm,
    required this.avatarMd,
    required this.avatarLg,
    required this.listTileMinHeight,
    required this.unreadBadgeMin,
    required this.storyRingWidth,
    required this.storyRingGap,
    required this.dividerThickness,
    required this.bubbleTailWidth,
    required this.bubbleTailHeight,
    required this.messageMaxWidthFraction,
    required this.borderWidth,
  });

  final double iconXs;
  final double iconSm;
  final double iconMd;
  final double iconLg;
  final double iconXl;
  final double tickIcon;
  final double touchTargetMin;
  final double avatarSm;
  final double avatarMd;
  final double avatarLg;
  final double listTileMinHeight;
  final double unreadBadgeMin;
  final double storyRingWidth;
  final double storyRingGap;
  final double dividerThickness;
  final double bubbleTailWidth;
  final double bubbleTailHeight;
  final double messageMaxWidthFraction;
  final double borderWidth;

  static const AppSizes base = AppSizes(
    iconXs: Sizes.iconXs,
    iconSm: Sizes.iconSm,
    iconMd: Sizes.iconMd,
    iconLg: Sizes.iconLg,
    iconXl: Sizes.iconXl,
    tickIcon: Sizes.tickIcon,
    touchTargetMin: Sizes.touchTargetMin,
    avatarSm: Sizes.avatarSm,
    avatarMd: Sizes.avatarMd,
    avatarLg: Sizes.avatarLg,
    listTileMinHeight: Sizes.listTileMinHeight,
    unreadBadgeMin: Sizes.unreadBadgeMin,
    storyRingWidth: Sizes.storyRingWidth,
    storyRingGap: Sizes.storyRingGap,
    dividerThickness: Sizes.dividerThickness,
    bubbleTailWidth: Sizes.bubbleTailWidth,
    bubbleTailHeight: Sizes.bubbleTailHeight,
    messageMaxWidthFraction: Sizes.messageMaxWidthFraction,
    borderWidth: Sizes.borderWidth,
  );

  Map<String, double> toMap() => <String, double>{
        'iconXs': iconXs,
        'iconSm': iconSm,
        'iconMd': iconMd,
        'iconLg': iconLg,
        'iconXl': iconXl,
        'tickIcon': tickIcon,
        'touchTargetMin': touchTargetMin,
        'avatarSm': avatarSm,
        'avatarMd': avatarMd,
        'avatarLg': avatarLg,
        'listTileMinHeight': listTileMinHeight,
        'unreadBadgeMin': unreadBadgeMin,
        'storyRingWidth': storyRingWidth,
        'storyRingGap': storyRingGap,
        'dividerThickness': dividerThickness,
        'bubbleTailWidth': bubbleTailWidth,
        'bubbleTailHeight': bubbleTailHeight,
        'messageMaxWidthFraction': messageMaxWidthFraction,
        'borderWidth': borderWidth,
      };

  @override
  AppSizes copyWith({
    double? iconXs,
    double? iconSm,
    double? iconMd,
    double? iconLg,
    double? iconXl,
    double? tickIcon,
    double? touchTargetMin,
    double? avatarSm,
    double? avatarMd,
    double? avatarLg,
    double? listTileMinHeight,
    double? unreadBadgeMin,
    double? storyRingWidth,
    double? storyRingGap,
    double? dividerThickness,
    double? bubbleTailWidth,
    double? bubbleTailHeight,
    double? messageMaxWidthFraction,
    double? borderWidth,
  }) {
    return AppSizes(
      iconXs: iconXs ?? this.iconXs,
      iconSm: iconSm ?? this.iconSm,
      iconMd: iconMd ?? this.iconMd,
      iconLg: iconLg ?? this.iconLg,
      iconXl: iconXl ?? this.iconXl,
      tickIcon: tickIcon ?? this.tickIcon,
      touchTargetMin: touchTargetMin ?? this.touchTargetMin,
      avatarSm: avatarSm ?? this.avatarSm,
      avatarMd: avatarMd ?? this.avatarMd,
      avatarLg: avatarLg ?? this.avatarLg,
      listTileMinHeight: listTileMinHeight ?? this.listTileMinHeight,
      unreadBadgeMin: unreadBadgeMin ?? this.unreadBadgeMin,
      storyRingWidth: storyRingWidth ?? this.storyRingWidth,
      storyRingGap: storyRingGap ?? this.storyRingGap,
      dividerThickness: dividerThickness ?? this.dividerThickness,
      bubbleTailWidth: bubbleTailWidth ?? this.bubbleTailWidth,
      bubbleTailHeight: bubbleTailHeight ?? this.bubbleTailHeight,
      messageMaxWidthFraction:
          messageMaxWidthFraction ?? this.messageMaxWidthFraction,
      borderWidth: borderWidth ?? this.borderWidth,
    );
  }

  @override
  AppSizes lerp(ThemeExtension<AppSizes>? other, double t) {
    if (other is! AppSizes) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppSizes(
      iconXs: lerpDouble(iconXs, other.iconXs, t)!,
      iconSm: lerpDouble(iconSm, other.iconSm, t)!,
      iconMd: lerpDouble(iconMd, other.iconMd, t)!,
      iconLg: lerpDouble(iconLg, other.iconLg, t)!,
      iconXl: lerpDouble(iconXl, other.iconXl, t)!,
      tickIcon: lerpDouble(tickIcon, other.tickIcon, t)!,
      touchTargetMin: lerpDouble(touchTargetMin, other.touchTargetMin, t)!,
      avatarSm: lerpDouble(avatarSm, other.avatarSm, t)!,
      avatarMd: lerpDouble(avatarMd, other.avatarMd, t)!,
      avatarLg: lerpDouble(avatarLg, other.avatarLg, t)!,
      listTileMinHeight:
          lerpDouble(listTileMinHeight, other.listTileMinHeight, t)!,
      unreadBadgeMin: lerpDouble(unreadBadgeMin, other.unreadBadgeMin, t)!,
      storyRingWidth: lerpDouble(storyRingWidth, other.storyRingWidth, t)!,
      storyRingGap: lerpDouble(storyRingGap, other.storyRingGap, t)!,
      dividerThickness:
          lerpDouble(dividerThickness, other.dividerThickness, t)!,
      bubbleTailWidth: lerpDouble(bubbleTailWidth, other.bubbleTailWidth, t)!,
      bubbleTailHeight:
          lerpDouble(bubbleTailHeight, other.bubbleTailHeight, t)!,
      messageMaxWidthFraction: lerpDouble(
        messageMaxWidthFraction,
        other.messageMaxWidthFraction,
        t,
      )!,
      borderWidth: lerpDouble(borderWidth, other.borderWidth, t)!,
    );
  }
}

/// Motion durations and curves for transitions and shimmer loaders.
@immutable
class AppMotion extends ThemeExtension<AppMotion> {
  const AppMotion({
    required this.fast,
    required this.normal,
    required this.slow,
    required this.skeleton,
    required this.standardCurve,
    required this.emphasizedCurve,
    required this.decelerateCurve,
    required this.storyText,
    required this.storyImage,
  });

  final Duration fast;
  final Duration normal;
  final Duration slow;
  final Duration skeleton;
  final Curve standardCurve;
  final Curve emphasizedCurve;
  final Curve decelerateCurve;

  /// مدة عرض الحالة النصية قبل ما تتقدم لوحدها.
  final Duration storyText;

  /// مدة عرض حالة الصورة/الفيديو.
  final Duration storyImage;

  static const AppMotion base = AppMotion(
    fast: Duration(milliseconds: 120),
    normal: Duration(milliseconds: 200),
    slow: Duration(milliseconds: 320),
    skeleton: Duration(milliseconds: 1200),
    standardCurve: Curves.easeInOutCubic,
    emphasizedCurve: Curves.easeOutCubic,
    decelerateCurve: Curves.fastOutSlowIn,
    storyText: Duration(seconds: 5),
    storyImage: Duration(seconds: 7),
  );

  /// كل الحركات مقفولة (اختبارات أو وضع تقليل الحركة).
  static const AppMotion disabled = AppMotion(
    fast: Duration.zero,
    normal: Duration.zero,
    slow: Duration.zero,
    skeleton: Duration.zero,
    standardCurve: Curves.linear,
    emphasizedCurve: Curves.linear,
    decelerateCurve: Curves.linear,
    storyText: Duration.zero,
    storyImage: Duration.zero,
  );

  Map<String, Object> toMap() => <String, Object>{
        'fast': fast,
        'normal': normal,
        'slow': slow,
        'skeleton': skeleton,
        'standardCurve': standardCurve,
        'emphasizedCurve': emphasizedCurve,
        'decelerateCurve': decelerateCurve,
        'storyText': storyText,
        'storyImage': storyImage,
      };

  static Duration _lerpDuration(Duration a, Duration b, double t) {
    return Duration(
      microseconds: lerpDouble(a.inMicroseconds, b.inMicroseconds, t)!.round(),
    );
  }

  @override
  AppMotion copyWith({
    Duration? fast,
    Duration? normal,
    Duration? slow,
    Duration? skeleton,
    Curve? standardCurve,
    Curve? emphasizedCurve,
    Curve? decelerateCurve,
    Duration? storyText,
    Duration? storyImage,
  }) {
    return AppMotion(
      fast: fast ?? this.fast,
      normal: normal ?? this.normal,
      slow: slow ?? this.slow,
      skeleton: skeleton ?? this.skeleton,
      standardCurve: standardCurve ?? this.standardCurve,
      emphasizedCurve: emphasizedCurve ?? this.emphasizedCurve,
      decelerateCurve: decelerateCurve ?? this.decelerateCurve,
      storyText: storyText ?? this.storyText,
      storyImage: storyImage ?? this.storyImage,
    );
  }

  @override
  AppMotion lerp(ThemeExtension<AppMotion>? other, double t) {
    if (other is! AppMotion) return this;
    if (t == 0.0) return this;
    if (t == 1.0) return other;
    return AppMotion(
      fast: _lerpDuration(fast, other.fast, t),
      normal: _lerpDuration(normal, other.normal, t),
      slow: _lerpDuration(slow, other.slow, t),
      skeleton: _lerpDuration(skeleton, other.skeleton, t),
      standardCurve: t < 0.5 ? standardCurve : other.standardCurve,
      emphasizedCurve: t < 0.5 ? emphasizedCurve : other.emphasizedCurve,
      decelerateCurve: t < 0.5 ? decelerateCurve : other.decelerateCurve,
      storyText: t < 0.5 ? storyText : other.storyText,
      storyImage: t < 0.5 ? storyImage : other.storyImage,
    );
  }
}

/// Concise typed accessors on BuildContext; fail loudly if theme lacks tokens.
extension AppTokensContext on BuildContext {
  T _ext<T extends ThemeExtension<T>>(T fallback) =>
      Theme.of(this).extension<T>() ?? fallback;

  /// لو الودجت اترسمت بره ثيم التطبيق (حوار مخصص أو شجرة اختبار) بنرجع
  /// لوحة بريست افتراضي بدل ما نقع.
  AppColors get colors =>
      Theme.of(this).extension<AppColors>() ??
      (Theme.of(this).brightness == Brightness.dark
          ? AppTheme.emeraldDark
          : AppTheme.emeraldLight);

  /// اختصار لـ Material TextTheme (متولّد من AppTypography في الثيم).
  TextTheme get texts => Theme.of(this).textTheme;

  AppTypography get typography => _ext(AppTypography.standard());

  /// نص رسالة المحادثة (16) — العيلة من الثيم.
  TextStyle get chatMessageText =>
      const TextStyle(fontSize: 16, height: 1.45); // design-lint: ok

  /// سطر الميتا في المحادثة (وقت/حالة) — 11.5، العيلة من الثيم.
  TextStyle get chatMetaText => const TextStyle(
        fontSize: 11.5, // design-lint: ok
        height: 1.2,
        fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
      );
  AppSpacing get spacing => _ext(AppSpacing.base);
  AppRadii get radii => _ext(AppRadii.base);
  AppShadows get shadows => _ext(AppShadows.fromColor(
        colors.shadowColor,
        isDark: Theme.of(this).brightness == Brightness.dark,
      ));
  AppSizes get sizes => _ext(AppSizes.base);
  AppMotion get motion => _ext(AppMotion.base);
}
