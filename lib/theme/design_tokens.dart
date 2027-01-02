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

  /// خط نص الرسايل والوقت في الشات: Noto Naskh Arabic (SIL OFL 1.1).
  ///
  /// ده نفس خط العربي اللي واتساب أندرويد بيرسمه على أجهزة أندرويد
  /// (خط النظام العربي = Naskh)، ومشحون جوه التطبيق في
  /// assets/fonts/noto_naskh فالشكل واحد على كل جهاز.
  ///
  /// قبل كده كان `NotoSansArabic` — وهو **مش معلَن في pubspec**، فما كانش
  /// بيتشحن أصلاً وأي نص بيطلبه كان بيرجع لخط الجهاز. وده اللي كان بيخلّي
  /// النص بخط والوقت بخط تاني.
  static const String chatFamily = 'NotoNaskhArabic';

  /// خط بديل (Noto Sans Arabic) — مشحون في assets/fonts/noto_sans_arabic
  /// للمقارنة بس، ومش مستخدم في الإنتاج.
  static const String chatSansLegacy = 'NotoSansArabic';

  /// عيلة أيقونات ماتيريال: الرسم بالجليف محتاج العيلة صريحة، فبنجيبها من
  /// هنا بدل ما تتكتب في الرسّام.
  static const String iconFamily = 'MaterialIcons';

  /// خط بديل لشاشة المحادثة — للقطات المقارنة بس (Naskh مقابل Cairo).
  /// الإنتاج بيسيبه null، فالشاشة بتستخدم [chatNaskh].
  static String? chatFontOverride;

  /// نسخة من الثيم بخط المحادثة بدل خط النظام. الشاشات بتستخدم الدالة دي
  /// بدل ما تكتب اسم الخط بنفسها.
  static ThemeData withChatFont(ThemeData base) => base.copyWith(
        textTheme: base.textTheme.apply(
          fontFamily: chatFontOverride ?? chatFamily,
          // البدائل ضرورية: Naskh مفيهوش حروف لاتينية، ومن غيرها المتصفح
          // بيرسم «QA Test» بخط سيريف (Times) جوّه واجهة عربية.
          fontFamilyFallback: chatFallback,
        ),
      );

  /// أسماء بديلة لو حرف مش موجود في Cairo (رموز نادرة أو حروف مش عربية
  /// ولا لاتينية): بنروح لأول خط على الجهاز/المتصفح فيه الحرف.
  static const List<String> fallback = <String>[
    'Noto Sans Arabic',
    'Noto Naskh Arabic',
    // إيموجي: على الويب Cairo مفيهوش رموز الإيموجي، فبتطلع مربعات فاضية.
    'Noto Color Emoji',
    'Apple Color Emoji',
    'Segoe UI Emoji',
    'Segoe UI',
    'Arial',
    'sans-serif',
  ];

  /// البدائل لخط المحادثة (Naskh). Cairo أولها لأنه بيغطّي اللاتيني
  /// والأرقام، فالنص الإنجليزي جوّه واجهة عربية يطلع بخط التطبيق مش سيريف.
  static const List<String> chatFallback = <String>['Cairo', ...fallback];
}

/// ستايل أي نص صغير فيه أرقام عربية-هندية (شارات، عدّادات، تواريخ، مدد).
///
/// Cairo بيرسم «٢» زاوية حادة، وعلى المقاسات الصغيرة (11–13) بتتقري مربّع.
/// Noto Sans Arabic — نفس خط نص الرسايل — بيرسمها رقم واضح، فبنبدّل عيلة
/// الخط للنص ده بس ونسيب الحجم والوزن واللون زي ما هما.
TextStyle digitText(TextStyle base) =>
    base.copyWith(fontFamily: AppFonts.chatFamily);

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
    required this.accentGold,
    required this.onAccentGold,
    required this.accentGoldBorder,
    required this.accentGoldSubtle,
    required this.accentGoldOnBubbleOut,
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
    required this.callCanvas,
    required this.storyTextOnBright,
    required this.pressedOverlay,
    required this.hoverOverlay,
    required this.selectedRowBg,
    required this.unreadHighlightBg,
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

  /// الذهب: لون التمييز الوحيد فوق الباليت (اسم المتصل، الدبوس، الشعار،
  /// زر الإرسال). [onAccentGold] هو النص/الأيقونة اللي فوقه.
  final Color accentGold;
  final Color onAccentGold;

  /// حد ذهبي: بيعدّي ٣:١ على السطح والكارت (حدود الفقاعات والشريط المثبت).
  final Color accentGoldBorder;

  /// سطح دافئ خفيف بلمسة ذهب (الشريط المثبت، كارت البروفايل).
  final Color accentGoldSubtle;

  /// ذهب النص جوه الفقاعة الصادرة (اقتباس الرد).
  final Color accentGoldOnBubbleOut;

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

  /// ستارة العارض ملء الشاشة: 0xA6 في الفاتح و0xB3 في الغامق (أغمق ستارة
  /// في التطبيق).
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

  /// خلفية الصف المحدد (اختيار محادثة، عنصر مختار في شيت).
  ///
  /// لون معتم محسوب من [primary] فوق [surface] — مش شفافية فوق خلفية
  /// مجهولة، عشان التباين يبقى مضمون مهما كانت الخلفية تحته.
  final Color selectedRowBg;

  /// خلفية الصف اللي فيه رسائل لسه مقروءتش — أهدى من [selectedRowBg].
  final Color unreadHighlightBg;

  /// كانفس شاشة المكالمة: غامق دايمًا، بلون الباليت (emerald أو ocean).
  final Color callCanvas;

  /// نص غامق فوق خلفيات الحالات الفاتحة (الصور الساطعة).
  final Color storyTextOnBright;

  /// طبقة الضغط على الصفوف والكروت والأزرار: [textPrimary] بشفافية.
  ///
  /// لون جاهز للرسم فوق أي خلفية، مش رقم شفافية مكتوب في الشاشة.
  final Color pressedOverlay;

  /// طبقة التحويم بالماوس على الويب: [textPrimary] بشفافية أهدى.
  final Color hoverOverlay;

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
        'accentGold': accentGold,
        'onAccentGold': onAccentGold,
        'accentGoldBorder': accentGoldBorder,
        'accentGoldSubtle': accentGoldSubtle,
        'accentGoldOnBubbleOut': accentGoldOnBubbleOut,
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
        'callCanvas': callCanvas,
        'storyTextOnBright': storyTextOnBright,
        'selectedRowBg': selectedRowBg,
        'unreadHighlightBg': unreadHighlightBg,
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
    Color? accentGold,
    Color? onAccentGold,
    Color? accentGoldBorder,
    Color? accentGoldSubtle,
    Color? accentGoldOnBubbleOut,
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
    Color? callCanvas,
    Color? storyTextOnBright,
    Color? pressedOverlay,
    Color? hoverOverlay,
    Color? selectedRowBg,
    Color? unreadHighlightBg,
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
      accentGold: accentGold ?? this.accentGold,
      onAccentGold: onAccentGold ?? this.onAccentGold,
      accentGoldBorder: accentGoldBorder ?? this.accentGoldBorder,
      accentGoldSubtle: accentGoldSubtle ?? this.accentGoldSubtle,
      accentGoldOnBubbleOut:
          accentGoldOnBubbleOut ?? this.accentGoldOnBubbleOut,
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
      callCanvas: callCanvas ?? this.callCanvas,
      storyTextOnBright: storyTextOnBright ?? this.storyTextOnBright,
      pressedOverlay: pressedOverlay ?? this.pressedOverlay,
      hoverOverlay: hoverOverlay ?? this.hoverOverlay,
      selectedRowBg: selectedRowBg ?? this.selectedRowBg,
      unreadHighlightBg: unreadHighlightBg ?? this.unreadHighlightBg,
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
      accentGold: Color.lerp(accentGold, other.accentGold, t)!,
      onAccentGold: Color.lerp(onAccentGold, other.onAccentGold, t)!,
      accentGoldBorder:
          Color.lerp(accentGoldBorder, other.accentGoldBorder, t)!,
      accentGoldSubtle:
          Color.lerp(accentGoldSubtle, other.accentGoldSubtle, t)!,
      accentGoldOnBubbleOut:
          Color.lerp(accentGoldOnBubbleOut, other.accentGoldOnBubbleOut, t)!,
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
      mediaScrimStrong:
          Color.lerp(mediaScrimStrong, other.mediaScrimStrong, t)!,
      onMediaSoft: Color.lerp(onMediaSoft, other.onMediaSoft, t)!,
      onMediaBorder: Color.lerp(onMediaBorder, other.onMediaBorder, t)!,
      onMediaDim: Color.lerp(onMediaDim, other.onMediaDim, t)!,
      dangerOnMedia: Color.lerp(dangerOnMedia, other.dangerOnMedia, t)!,
      mediaCanvas: Color.lerp(mediaCanvas, other.mediaCanvas, t)!,
      callCanvas: Color.lerp(callCanvas, other.callCanvas, t)!,
      storyTextOnBright:
          Color.lerp(storyTextOnBright, other.storyTextOnBright, t)!,
      pressedOverlay: Color.lerp(pressedOverlay, other.pressedOverlay, t)!,
      hoverOverlay: Color.lerp(hoverOverlay, other.hoverOverlay, t)!,
      selectedRowBg: Color.lerp(selectedRowBg, other.selectedRowBg, t)!,
      unreadHighlightBg:
          Color.lerp(unreadHighlightBg, other.unreadHighlightBg, t)!,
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
///
/// الأساس مضاعفات 2 (u2/u4/u6/u8/u10…) عشان الخط العربي المشحون محتاج فراغ
/// أوسع شوية من اللاتيني. فيه خطوات فردية مقصودة (u1/u3/u13/u18/u22) للفواصل
/// الرفيعة والفراغات المحسوبة، والخطوات فوق 32 بلوكات تخطيط (سكيلتون، مساحات
/// ميديا) مش فراغ بين عنصرين.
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
  static const double u56 = 56;
  static const double u64 = 64;

  /// ارتفاع صف إعداد بحد أدنى (شاشة إعدادات التحديث): ٦٨dp.
  static const double u68 = 68;
  static const double u72 = 72;
  static const double u88 = 88;
  static const double u108 = 108;
  static const double u120 = 120;
  static const double u140 = 140;
}

/// صفوف الإعدادات — الأرقام من layouts الـAPK مش من الذوق.
///
/// المصدر: `SettingsRowIconText` و`SettingsRowPrivacyLinearLayout` في
/// `res/layout/APKTOOL_RENAMED_0x7f0e1544.xml` و`0x7f0e007c.xml`، وستايلات
/// الصف `0x7f150298` / `0x7f1503fa`، وستايل العنوان `0x7f150401`
/// (`textSize = 0x7f071381` = 16sp) والشرح `0x7f150400`
/// (`textSize = 0x7f071387` = 14sp، مع `lineSpacingExtra = 3dp`).
abstract final class SettingsType {
  /// حشو الصف أفقيًا: 24dp (`0x7f070f85`).
  static const double rowHorizontalPadding = 24;

  /// حشو الصف رأسيًا: 16dp (`0x7f070f89`).
  static const double rowVerticalPadding = 16;

  /// عنوان الصف: 16sp.
  static const double rowTitleSize = 16;

  /// شرح الصف: 14sp.
  static const double rowSubtitleSize = 14;

  /// `lineSpacingExtra` لسطر الشرح: 3dp.
  static const double rowSubtitleLineSpacing = 3;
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

  /// استدارة سطح سفلي (BottomSheet): 24.
  static const double sheet = 24;

  /// استدارة فقاعة الشات: 12dp.
  /// مقاسة من لقطاته (1080x2400): الزاوية ~٣٥px على كثافة ٣x ≈ ١٢dp.
  /// الرسائل القصيرة بتبان شبه كبسولة لأن ارتفاعها ~٣٦dp ونصف القطر
  /// بيغطي تلت الارتفاع — مش لأن النصف أكبر.
  static const double bubble = 12;
}

/// سلّم الاستدارة الموحّد: أربع درجات بس لكل عنصر في الواجهة.
///
/// شاشة المحادثة كانت بتستخدم تسع قيم استدارة مختلفة (١٫٥، ٦، ٨، ١٠، ١٢،
/// ١٦، ١٨، ٢٠، ٢٤) — كل عنصر برقمه، فمفيش شكل واحد بيتكرر. السلّم ده
/// بيحوّلهم لأربع درجات: صغير، متوسط، كبير، دائري كامل.
///
/// القاعدة: كل عنصر بياخد الدرجة **الأقرب** لشكله اللي كان — إحنا بنشيل
/// العشوائية مش بنعيد التصميم، فالشكل ما بيتغيّرش جامد.
///
/// الأرقام هي نفس أرقام [AppRadii] (sm/md/lg/pill): السلّم واحد في التطبيق
/// كله، والفرق إن الأسماء هنا بتقول **دور** العنصر مش مقاسه.
abstract final class Corners {
  /// صغير (٨): شرائح التاريخ، الرسايل النظامية، أزرار صغيرة، شرايط رفيعة.
  static const double small = Radii.r8;

  /// متوسط (١٢): الفقاعة، الميديا، الكروت، حقل الاقتباس، التحديد.
  static const double medium = Radii.r12;

  /// كبير (١٦): الكروت الكبيرة، شرائح المرفقات، سكيليتون التحميل.
  static const double large = Radii.r16;

  /// دائري كامل: الأزرار الدائرية، أشرطة التقدم، كبسولة حقل الكتابة.
  static const double round = Radii.pill;
}

/// توكنات حركة مأخوذة كأرقام من WhatsGo/ui/theme/Motion.kt (GPL-3.0).
///
/// الأرقام بس اللي اتاخدت — مفيش كود منقول، عشان الترخيص. الـspring عندنا
/// بيتكتب [SpringDescription] بمعامل تخميد، والمرجع بيدي نسبة تخميد،
/// فالحساب: c = 2 * ζ * sqrt(k)  (الكتلة = 1).
abstract final class WaMotion {
  const WaMotion._();

  // منحنيات Material 3 المكافئة (cubic-bezier في المرجع).
  static const Curve emphasizedDecelerate = Cubic(0.05, 0.7, 0.1, 1.0);
  static const Curve emphasizedAccelerate = Cubic(0.3, 0.0, 0.8, 0.15);

  // موضع/حجم — ممكن يتجاوز.
  static const SpringDescription spatialFast =
      SpringDescription(mass: 1, stiffness: 800, damping: 33.9); // ζ=0.6
  static const SpringDescription spatialDefault =
      SpringDescription(mass: 1, stiffness: 380, damping: 31.2); // ζ=0.8
  static const SpringDescription spatialSlow =
      SpringDescription(mass: 1, stiffness: 200, damping: 22.6); // ζ=0.8

  // نمو layout من غير تذبذب.
  static const SpringDescription spatialSettle =
      SpringDescription(mass: 1, stiffness: 450, damping: 42.4); // ζ=1.0

  // سلايد شاشة كاملة.
  static const SpringDescription spatialNoBounce =
      SpringDescription(mass: 1, stiffness: 700, damping: 52.9); // ζ=1.0

  // لون/شفافية — ممنوع overshoot.
  static const SpringDescription effectsFast =
      SpringDescription(mass: 1, stiffness: 3800, damping: 123.3); // ζ=1.0
  static const SpringDescription effectsDefault =
      SpringDescription(mass: 1, stiffness: 1600, damping: 80.0); // ζ=1.0
  static const SpringDescription effectsSlow =
      SpringDescription(mass: 1, stiffness: 800, damping: 56.6); // ζ=1.0

  /// نقط الكتابة: قطر 7، دورة 1.2s، تأخير 160ms بين النقط، وارتفاع 3.
  static const double typingDotSize = 7;
  static const Duration typingCycle = Duration(milliseconds: 1200);
  static const Duration typingStagger = Duration(milliseconds: 160);
  static const double typingDotLift = 3;

  /// موجة سكيليتون قايمة الشات: 1200ms خطية، شفافية 0.7 + 0.3*cos.
  static const Duration skeletonWave = Duration(milliseconds: 1200);
}

/// لون حلقة أفاتار المكالمة.
///
/// زمردي العلامة نفسه في الوضعين: `primary` في الوضع الغامق بيطلع فاتح
/// (نيون) على كانفس المكالمة الغامق، والحلقة المفروض تفضل بنفس سطوع
/// زمردي التطبيق. توكن واحد للحلقة الثابتة وللحلقة اللي بتتمدّد أثناء
/// الرنين، عشان نفس العنصر ما يطلعش بلونين.
const Color callRingColor = Color(0xFF007F5F);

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

  /// الزر العائم (محادثة جديدة / لوحة الأرقام): ٥٦dp.
  static const double fab = 56;

  /// زر pill بعرض الكارت في أول المحادثة (كارت الحساب التجاري، ك-٤):
  /// ٤٠dp — نفس مقاس أزرار واتساب المقاسة 305×40.
  static const double pillButton = 40;
  static const double avatarSm = 40;
  static const double avatarMd = 52;
  static const double avatarLg = 64;

  /// أيقونة الحالة الفارغة الكبيرة (شاشة الكاميرا من غير صورة).
  static const double iconHero = 64;

  /// أيقونة كبيرة في شاشة خطأ/حالة (أكبر من iconXxl وأصغر من iconHero).
  /// اسمها مش iconXl لأن iconXl موجودة بـ٢٨ ومستخدمة في ١٣ مكان.
  static const double iconDisplay = 56;

  /// سُمك حلقة التحميل الدائرية الصغيرة.
  static const double spinnerStroke = 2;

  /// أيقونات أصغر من [iconSm] المستخدمة فعلًا في الشاشات — القيمة زي ما هي
  /// في مكانها الأصلي (صفر تغيير بصري)، الاسم بس بيوصفها.
  ///
  /// سهم «تحويل» صغير جوه قائمة الرسالة (chat_bubble_core): ١٣.
  static const double iconMicro = 13;

  /// علامة «+» جوه دايرة صغيرة في زر «إنشاء ملصق» (sticker_picker_sheet): ١٧.
  static const double iconCompact = 17;

  /// ارتفاع صف حزمة في شيت الملصقات المطوّل.
  static const double stickerRowHeight = 52;

  /// أفاتار صف قائمة المحادثات: عمود الأفاتار في الـAPK عرضه ٨٠dp
  /// (16 + 48 + 16) والـWDSProfilePhoto مقاس medium = 48dp.
  static const double listAvatar = 48;
  static const double listTileMinHeight = 76;

  /// قطر أفاتار المكالمة (شاشة ١٢ في المواصفة).
  static const double callAvatarSize = 120;

  /// شريط البحث جوه المحادثة — من `layout/0x7f0e0734.xml` في الـAPK:
  /// حقل `search_src_text` ارتفاع 36dp وحشو نص 8dp، وسهمَي التنقّل
  /// `search_up`/`search_down` حشو 16dp، والمؤشر الدائري 32dp.
  static const double searchFieldHeight = 36;
  static const double searchTextPadding = 8;
  static const double searchIconPadding = 16;
  static const double searchSpinner = 32;

  /// ارتفاع شريط التقدم في عارض الحالة (شاشة ١١ في المواصفة).
  static const double progressBarHeight = 3;

  /// شارة غير المقروء في القايمة — (ي): 20×20.
  static const double unreadBadgeMin = 20;
  static const double storyRingWidth = 2.5;
  static const double storyRingGap = 2;

  /// أقل ارتفاع لصف إعدادات مسطّح (56) وأقصاه (64). صف المحادثة عنده
  /// [listTileMinHeight] لوحده (76).
  static const double rowMinHeight = 56;
  static const double rowMaxHeight = 64;

  /// فاصل شعري واحد بين صفوف القسم: 0.5.
  static const double hairlineDivider = 0.5;

  /// مقاس حرف الأفاتار كنسبة من القطر (0.4).
  static const double avatarInitialRatio = 0.4;

  /// مقبض السحب في السطح السفلي: 36×4.
  static const double sheetHandleWidth = 36;
  static const double sheetHandleHeight = 4;
  static const double dividerThickness = 0.8;

  /// حجم علامة القراءة جوه الفقاعة: أصغر من سطر الوقت عشان تبقى علامة،
  /// مش نص.
  static const double tickIconInline = 11;

  /// حجم علامة الحالة الكبيرة: ساعة الانتظار وعلامة الخطأ.
  static const double tickIconState = 12;

  /// أصغر حجم لرسمة في نقش خلفية المحادثة (الرسومات كبيرة ومقروءة).
  /// سُمك خط أيقونات النقشة بالـdp. مسارات Lucide بتقسّمه على معامل
  /// التكبير، فالأيقونة الكبيرة والصغيرة بيطلعوا بنفس السُمك البصري.
  static const double doodleStroke = 1.0;
  static const double doodleGlyphMin = 26;

  /// مدى تغيّر حجم الرسمة (من الأصغر لفوق).
  static const double doodleGlyphRange = 10;

  /// مسافة شبكة الرسومات الكبيرة.
  static const double doodleCell = 34;

  /// مسافة شبكة اللمسات الصغيرة (نقط ونجوم) اللي بتملا الفراغات.
  static const double doodleAccentCell = 19;

  /// نصف قطر النقطة الصغيرة.
  static const double doodleDotRadius = 1.3;

  /// حجم النجمة الصغيرة.
  static const double doodleAccentGlyph = 6;

  /// شفافية النقش فوق خلفية الشات: فاتح وغامق، ونقش الخلفية المخصّصة.
  static const double doodleAlphaLight = 0.08;
  // 0.0275: نص المواصفة (0.055) كان ضعف سطوع واتساب الحقيقي — القياس
  // على الخلفية الفاضية طلّع مدى ١٢ درجة بدل ~٦، فاتنصّف.
  /// شفافية النقشة على الوضع الداكن. كانت 0.02 فكانت بتختفي تماماً على
  /// #0B1014. مقاسة من لقطة المستخدم: الخلفية (13,18,22) وخط النقشة
  /// (33,41,44) → (33-11)/(255-11) ≈ 0.09.
  static const double doodleAlphaDark = 0.086;
  static const double doodleAlphaCustom = 0.065;

  /// أفاتار هيدر المحادثة.
  static const double avatarChatHeader = 36;

  /// قطر زر الإرسال/المايك الدائري في الكومبوزر.
  static const double sendButton = 48;

  /// قطر هدف اللمس حول أيقونة التشغيل في الرسالة الصوتية.
  ///
  /// مش مقاس الرسم: الرسم مثلث عادي من غير دايرة ولا تعبئة (زي واتساب)،
  /// وده اللي كان بيخلي الفقاعة أعلى من اللازم.
  static const double voicePlayButton = 20;

  /// عرض فقاعة الرسالة الصوتية.
  ///
  /// ثابت لكل الرسايل الصوتية مهما كان طول التسجيل أو شكل الموجة (زي
  /// واتساب)؛ على شاشة أضيق منه بناخد المتاح بدل ما نفيض.
  static const double voiceBubbleWidth = 232;

  /// ارتفاع الموجة جوه الفقاعة الصوتية.
  ///
  /// ١٨ مش ٢٦: مقاس واتساب المقيس من لقطة حقيقية — الموجة باند رفيع تحتل
  /// حوالي ثلث ارتفاع الفقاعة، مش عنصر ضخم. ٢٦ كانت بتخلي الفقاعة أعلى
  /// من واتساب بحوالي ١٠dp.
  static const double voiceWaveHeight = 34;

  /// قطر صورة المرسل جوه فقاعة الصوت (مقيس من لقطة واتساب: 125px على 2.75).
  static const double voiceAvatarSize = 45;

  /// شارة المايك على حافة صورة المرسل.
  static const double voiceMicBadge = 17;
  static const double voiceMicGlyph = 11;

  /// ارتفاع الصف الرفيع اللي تحت الموجة (المدة + وقت الرسالة + علامة القراءة).
  ///
  /// ١٨ = ارتفاع سطر الوقت (11.5sp × 1.2 ≈ 14) + شريط السرعة (١٧.٨ مع
  /// حشوه)، وثابت عشان ارتفاع الفقاعة ما يتغيّرش لما السرعة تظهر.
  static const double voiceMetaRowHeight = 16;

  /// مقاس نص المدة/الوقت جوه فقاعة الصوت (واتساب: 11sp).
  static const double voiceMetaTextSize = 11;

  /// المسافة بين رسالتين من نفس المرسل.
  static const double messageGapSameSender = 2;

  /// المسافة بين رسالتين من مرسلين مختلفين.
  static const double messageGapDifferentSender = 12;

  static const double bubbleTailWidth = 8;
  static const double bubbleTailHeight = 13;
  static const double messageMaxWidthFraction = 0.80;
  static const double borderWidth = 1;

  /// حد حالة التركيز/الاختيار: أتخن من [borderWidth] عشان يبان.
  static const double focusBorderWidth = 2;

  /// أدنى ارتفاع لشريط «رسالة مثبتة» أعلى المحادثة.
  static const double pinnedBarMinHeight = 48;

  /// قطر نقطة التسجيل الحمراء.
  static const double recordingDotSize = 10;

  /// الحد المرجعي لمقاس عرض الملصق في المحادثة والمعاينات؛ الخلايا الأصغر
  /// (مثل شبكة الاختيار) تقيّده بقيود المساحة المتاحة بدل رقم مكرر.
  static const double stickerDisplaySide = 140;

  /// أدنى مقاس لخلية ملصق في شبكة الملصقات.
  static const double stickerTileMin = 88;

  /// ارتفاع عيّنة خلفية المحادثة في شيت الخلفيات.
  static const double wallpaperPreviewHeight = 108;

  /// عمود الموجة الصوتية: العرض والفراغ وأقصى ارتفاع.
  static const double waveformBarWidth = 2.18;

  /// ارتفاع حبة السرعة اللي بتقعد مكان صورة المرسل وقت التشغيل.
  static const double voicePlayPillHeight = 26;

  /// المسافة بين عمودين في موجة الرسالة (واتساب: 4.36dp).
  /// أقل ارتفاع لعمود في الموجة — عشان كل خانة ترسم عمود والموجة
  /// تفضل متصلة مش متقطّعة.
  static const double waveformMinBarHeight = 1.5;

  /// مقاس مثلث التشغيل (واتساب: 22dp).
  static const double voicePlayGlyph = 16;

  /// الفراغ بين الأعمدة = عرض العمود، فالـpitch الكلي 4.36dp (واتساب).
  static const double waveformBarGap = 2.18;

  /// نصف قطر نقطة التقدم على الموجة (واتساب: ٥-٦dp).
  static const double waveformDotRadius = 5;
  static const double waveformMaxHeight = 28;

  /// قطر أزرار المكالمة الدائرية.
  static const double callButtonSize = 64;
  static const double ringSpread = 2;
  static const double textShadowBlur = 6;
  static const Offset textShadowOffset = Offset(0, 2);
}

/// مقاسات فقاعة الميديا (صورة/فيديو) في المحادثة.
///
/// كانت 262/320/64 مكتوبة جوّه `chat_media_bubble` (وواحدة منهم كانت
/// معلمة باستثناء design-lint). القيم زي ما هي بالظبط، فاللقطات ما
/// بتتحركش.
abstract final class ChatMediaMetrics {
  /// أقصى عرض لصندوق الميديا جوه الفقاعة.
  static const double maxWidth = 262;

  /// أقصى ارتفاع: اللي نسبة صورته تعدّيه بيتقص عند السقف ده بـcover.
  static const double maxHeight = 320;

  /// أصغر ضلع (عرض أو ارتفاع) عشان الصورة تفضل قابلة للمس.
  static const double minSide = 64;
}

/// مقاسات قائمة الضغط المطوّل والتفاعلات (الفقاعة المرفوعة + شريط الإيموجي
/// + قائمة الأفعال).
///
/// الودجت نفسه (`message_context_overlay`) مكتوب من غير أي رقم: كل مسافة
/// واستدارة وشفافية ومدة بتتسحب من هنا أو من [Space]/[Radii]/[Sizes]/
/// [Opacities]/[AppMotion]، واللي مش موجود فيهم بيضاف هنا.
abstract final class MessageOverlayMetrics {
  /// قوة ضباب الخلفية (BackdropFilter) تحت القائمة.
  static const double blurSigma = 12;

  /// ظل الفقاعة المرفوعة. مش لون واجهة: ده أسود شفاف بيتحط تحت الفقاعة
  /// عشان يفصلها عن الشات اللي وراها، فمكانه هنا مش في باليتة الشات.
  static const Color previewShadow = Color(0x73000000);

  /// ارتفاع شريط الإيموجي.
  ///
  /// المرجع (واتساب ١٠٨٠×٢٤٠٠ لشاشة ٣٦٠×٨٠٠) بيقيس ٤٧: `Space.u48` هي أقرب
  /// خطوة موجودة في السلّم، والفرق بكسل واحد.
  static const double reactionBarHeight = Space.u48;

  /// حجم الإيموجي نفسه جوه الشريط.
  ///
  /// المرجع بيقيس ٢٩؛ `Sizes.iconXl` (٢٨) هي أقرب مقاس موجود.
  static const double reactionEmojiSize = Sizes.iconXl;

  /// هدف اللمس لكل إيموجي.
  ///
  /// المرجع بيقيس ٤٠ بالظبط، و`Space.u40` نفس القيمة.
  static const double reactionItemSize = Space.u40;

  /// عرض قائمة الأفعال.
  static const double actionMenuWidth = 236;

  /// ارتفاع صف الفعل الواحد.
  static const double actionRowHeight = 48;

  /// أقل ارتفاع بنسمح بيه للقائمة على شاشة قصيرة: صفين.
  static const double minMenuHeight = actionRowHeight * 2;

  /// ضباب الهالة اللي تحت الفقاعة المرفوعة.
  static const double previewShadowBlur = 28;

  /// الفقاعة وهي بتترفع (بداية الحركة) — أصغر من 1 شوية.
  static const double previewRestScale = 0.96;

  /// الفقاعة في آخر الحركة — أكبر من 1 شوية، فبتبان «مرفوعة» عن الشات.
  static const double previewLiftScale = 1.0;

  /// بداية تكبير القائمة (من 92% لـ100%).
  static const double menuEnterScale = 0.92;

  /// بداية تكبير شريط الإيموجي (من 85% لـ100%).
  static const double barEnterScale = 0.85;

  /// أقل ارتفاع متاح بنحسب عليه التخطيط على شاشة قصيرة.
  static const double minBlockHeight = 120;

  /// أقصى ارتفاع بيوصله الشريط وهو بيتدرّج (نسبة من مدة الفتح).
  static const double staggerMaxStart = 0.55;

  /// ارتفاع شريط الأدوات اللي بياخد مكان الهيدر وقت اختيار رسالة (من غير
  /// الـsafe area).
  static const double selectionBarHeight = kToolbarHeight;

  /// أقصى عدد أفعال بتتعرض كأيقونات في شريط الأدوات؛ الباقي في «⋮».
  ///
  /// المرجع بيرسم ستة (معلومات، تحويل، نجمة، حذف، نسخ، رد) وبعدهم «⋮».
  static const int selectionBarMaxInline = 6;

  /// أقل مساحة لمس لأيقونة في شريط الأدوات.
  static const double selectionBarIconTarget = 40;

  /// قطر دايرة «+» في آخر شريط الإيموجي.
  static const double moreReactionsDiameter = 32;

  /// الإيموجي اللي بتفتحهم «+».
  static const List<String> extraReactions = <String>[
    '😀',
    '😃',
    '😄',
    '😁',
    '😆',
    '😅',
    '🤣',
    '😂',
    '🙂',
    '🙃',
    '😉',
    '😊',
    '😇',
    '🥰',
    '😍',
    '🤩',
    '😘',
    '😗',
    '😚',
    '😙',
    '🥲',
    '😋',
    '😛',
    '😜',
    '🤪',
    '😝',
    '🤗',
    '🤭',
    '🤫',
    '🤔',
    '😐',
    '😑',
    '😶',
    '😏',
    '😒',
    '🙄',
    '😬',
    '😮‍💨',
    '🤥',
    '😌',
    '😔',
    '😪',
    '🤤',
    '😴',
    '😷',
    '🤒',
    '🤕',
    '🤢',
    '👍',
    '👎',
    '👏',
    '🙌',
    '🤝',
    '🙏',
    '💪',
    '✌️',
    '❤️',
    '🧡',
    '💛',
    '💚',
    '💙',
    '💜',
    '🖤',
    '🤍',
    '🔥',
    '✨',
    '🎉',
    '😭',
    '😢',
    '😡',
    '🤬',
    '💔',
  ];
}

/// Opacity steps for overlays, tints and shadows.
///
/// الشفافية قيمة تصميم زي أي قيمة تانية: مفيش `0.45` مكتوب في شاشة. الاسم
/// بيقول الشدة (a45 = 45%)، والخطوة بتتضاف هنا أول ما التصميم يحتاجها —
/// مش قبل كده.
abstract final class Opacities {
  static const double a04 = 0.04;
  static const double a05 = 0.05;
  static const double a06 = 0.06;

  /// شفافية نقشة ورق الحائط في الشات (دودل خفيف فوق الخلفية).
  static const double a065 = 0.065;
  static const double a08 = 0.08;
  static const double a10 = 0.10;
  static const double a12 = 0.12;
  static const double a14 = 0.14;
  static const double a15 = 0.15;
  static const double a16 = 0.16;
  static const double a18 = 0.18;

  /// شفافية خلفية الإيموجي المختار في شريط التفاعل.
  static const double a20 = 0.20;
  static const double a25 = 0.25;
  static const double a28 = 0.28;
  static const double a35 = 0.35;
  static const double a38 = 0.38;
  static const double a40 = 0.40;
  static const double a45 = 0.45;
  static const double a54 = 0.54;
  static const double a55 = 0.55;
  static const double a60 = 0.60;
  static const double a70 = 0.70;
  static const double a75 = 0.75;
  static const double a78 = 0.78;
  static const double a80 = 0.80;
}

/// Layout widths: how wide a column of content is allowed to get.
///
/// على شاشة عريضة العمود بيتوقف عند حد أقصى بدل ما يتمدد؛ نفس الحدود دي
/// مستخدمة في الشاشات وفي أي ودجت جديد، ومفيش رقم عرض مكتوب في شاشة.
abstract final class Layout {
  /// أقصى عرض لنموذج (تسجيل الدخول، إنشاء حساب).
  static const double maxWidthForm = 460;

  /// أقصى عرض لعمود قايمة (الإعدادات، جهات الاتصال).
  static const double maxWidthList = 720;

  /// أقصى عرض لعمود المحادثة — الباقي فراغ على الجانبين.
  static const double maxWidthChat = 860;

  /// أقصى عرض لشيت سفلي أو حوار.
  static const double maxWidthSheet = 560;

  /// العرض المرجعي اللي نِسَب الواجهة بتتحسب عليه (٣٩٣ = عرض مرجعي).
  static const double referenceWidth = 393;

  /// سقف ارتفاع معاينة الوسائط (صورة/فيديو) قبل السكرول.
  static const double mediaPreviewMaxHeight = 520;

  /// أقصى عرض لقائمة سياق (قائمة الرسالة المطوّلة): بتطلع عند نقطة
  /// الضغط، فمحتاجة تبقى أضيق من الشيت.
  static const double maxWidthMenu = 320;

  /// سقف عرض فقاعة على الشاشات العريضة (الفقاعة نفسها نسبة من العرض).
  static const double bubbleMaxWidthWide = 520;

  /// فاصل الموبايل عن الشاشة المتوسطة (تابلت).
  static const double webBreakpointMedium = 600;

  /// فاصل الويب العريض (ديسكتوب).
  static const double webBreakpointWide = 960;

  /// عروض الشاشة اللي عندها التخطيط بيتحول (تابلت، ديسكتوب).
  static const List<double> webBreakpoints = <double>[
    webBreakpointMedium,
    webBreakpointWide,
  ];

  /// مسافة السكرول اللي بعدها بيّلة التاريخ في هيدر المحادثة تبقى ظاهرة
  /// بالكامل (opacity من 0 لـ1 على المسافة دي).
  static const double headerDatePillScroll = 120;

  /// حد السحب اللي بيفعّل الرد على الرسالة.
  static const double swipeReplyThreshold = 64;

  /// سقف حركة الفقاعة وهي بتتسحب للرد.
  ///
  /// أعلى من [swipeReplyThreshold] بـ16 عشان بعد التسليح يفضل فيه مسافة
  /// صغيرة الفقاعة بتتحركها بمقاومة (rubber-band) بدل ما تخبط في حيطة.
  static const double swipeReplyMaxDrag = 80;

  /// فوق نسبة التكبير دي التخطيط بيتحول للمقاس المضغوط.
  static const double textScaleCompactThreshold = 1.6;
}

/// Strict 4/8/12/16/24/32 spacing scale.
@immutable

/// نصوص صف قائمة المحادثات — الأرقام من APK واتساب 2.26.49.1.
///
/// الاسم `style 0x7f1502e4` = 17sp، والمعاينة `0x7f1502e0` (نمط
/// `single_msg_tv`) = 15sp، والوقت `0x7f150643` = 12sp. مفيش `lineHeight`
/// في أي ستايل من التلاتة، فـ`height: null` هنا مقصود: السطر بياخد
/// مقاييس الخط نفسه زي أندرويد.
/// عنوان هيدر القائمة — من `layout/0x7f0e0bac` (`toolbar_logo_text`):
/// 23.5sp، لزقان تحت بـ`paddingBottom` 13dp في بار 56dp.
abstract final class WaHeaderText {
  static const double size = 23.5;
  static const double bottomPadding = 13;

  static const TextStyle title =
      TextStyle(fontSize: size, fontWeight: FontWeight.w700);
}

abstract final class WaListRowText {
  static const TextStyle title =
      TextStyle(fontSize: 17, fontWeight: FontWeight.w600);

  static const TextStyle subtitle =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w400);

  // وزن الوقت من قسم (ي) في مرجع واتساب: 600 مش 500. المقاسات نفسها
  // بتاعة الـAPK (17/15/12) ومسيبة زي ما هي.
  static const TextStyle time =
      TextStyle(fontSize: 12, fontWeight: FontWeight.w600);
}

/// قياسات شرائح الفلاتر — من قسم (ك-٦) في المرجع: ارتفاع 32، كبسولة كاملة،
/// حد 1px، خط 13.33، وشريحة الأيقونة 36×32، وشريحة «غير مقروء» 95.
abstract final class WaChip {
  static const double height = 32;
  static const double iconWidth = 36;
  static const double unreadWidth = 95;
  static const double fontSize = 13.33;
  static const double borderAlpha = 0.1;
}

/// شريحة التاريخ جوه المحادثة — قسم (ي): ارتفاع 24، استدارة 6، حشو 4×12،
/// وخط 14.2.
abstract final class WaDateChip {
  static const double height = 24;
  static const double radius = Radii.r6;
  static const double paddingH = Space.u12;
  static const double paddingV = Space.u4;
  static const double fontSize = 14.2;
}

/// حقل البحث — (ك-٣) لقايمة الدردشات بنص 15، و(م-١) لجوه المحادثة بنص 14،
/// والارتفاع 40 في الحالتين.
abstract final class WaSearchField {
  static const double height = 40;
  static const double listFontSize = 15;
  static const double chatFontSize = 14;
}

/// منتقي التاريخ — (م-٣): عرض 330، خلية 44×40، دايرة اليوم المختار 28.
abstract final class WaDatePicker {
  static const double width = 330;
  static const double cellWidth = 44;
  static const double cellHeight = 40;
  static const double selectedDiameter = 28;
}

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
    required this.goldGlow,
  });

  final List<BoxShadow> none;
  final List<BoxShadow> card;
  final List<BoxShadow> floating;
  final List<BoxShadow> bubble;

  /// توهج ذهبي هادي حول العنصر المميز (زر الإرسال، الشعار، الحلقة الذهبية).
  ///
  /// مش ظل: لونه من [AppColors.accentGold] بشفافية هادية (١٨٪ غامق / ١٢٪
  /// فاتح)، فبينوّر حواف العنصر من غير ما يبان كبقعة.
  final List<BoxShadow> goldGlow;

  factory AppShadows.fromColor(
    Color shadowColor, {
    required bool isDark,
    required Color accentGold,
  }) {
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
      goldGlow: <BoxShadow>[
        BoxShadow(
          color: accentGold.withValues(alpha: isDark ? 0.18 : 0.12),
          blurRadius: 18,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }

  Map<String, List<BoxShadow>> toMap() => <String, List<BoxShadow>>{
        'none': none,
        'card': card,
        'floating': floating,
        'bubble': bubble,
        'goldGlow': goldGlow,
      };

  @override
  AppShadows copyWith({
    List<BoxShadow>? none,
    List<BoxShadow>? card,
    List<BoxShadow>? floating,
    List<BoxShadow>? bubble,
    List<BoxShadow>? goldGlow,
  }) {
    return AppShadows(
      none: none ?? this.none,
      card: card ?? this.card,
      floating: floating ?? this.floating,
      bubble: bubble ?? this.bubble,
      goldGlow: goldGlow ?? this.goldGlow,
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
      floating: BoxShadow.lerpList(floating, other.floating, t) ??
          const <BoxShadow>[],
      bubble:
          BoxShadow.lerpList(bubble, other.bubble, t) ?? const <BoxShadow>[],
      goldGlow: BoxShadow.lerpList(goldGlow, other.goldGlow, t) ??
          const <BoxShadow>[],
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
    required this.iconXxl,
    required this.ringSpread,
    required this.textShadowBlur,
    required this.textShadowOffset,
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

  /// أكبر أيقونة في التطبيق (أفاتار كبير، أيقونة نجاح).
  final double iconXxl;

  /// سُمك حلقة التمييز حوالين الفقاعة أو الصورة.
  final double ringSpread;

  /// نعومة ظل النص فوق الميديا.
  final double textShadowBlur;

  /// إزاحة ظل النص فوق الميديا.
  final Offset textShadowOffset;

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
    iconXxl: Sizes.iconXxl,
    ringSpread: Sizes.ringSpread,
    textShadowBlur: Sizes.textShadowBlur,
    textShadowOffset: Sizes.textShadowOffset,
  );

  Map<String, Object> toMap() => <String, Object>{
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
        'iconXxl': iconXxl,
        'ringSpread': ringSpread,
        'textShadowBlur': textShadowBlur,
        'textShadowOffset': textShadowOffset,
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
    double? iconXxl,
    double? ringSpread,
    double? textShadowBlur,
    Offset? textShadowOffset,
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
      iconXxl: iconXxl ?? this.iconXxl,
      ringSpread: ringSpread ?? this.ringSpread,
      textShadowBlur: textShadowBlur ?? this.textShadowBlur,
      textShadowOffset: textShadowOffset ?? this.textShadowOffset,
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
      iconXxl: lerpDouble(iconXxl, other.iconXxl, t)!,
      ringSpread: lerpDouble(ringSpread, other.ringSpread, t)!,
      textShadowBlur: lerpDouble(textShadowBlur, other.textShadowBlur, t)!,
      textShadowOffset:
          Offset.lerp(textShadowOffset, other.textShadowOffset, t)!,
    );
  }
}

/// منحنى الخروج: بيبدأ سريع ويهدى في الآخر (بدون ارتداد).
const Cubic motionExitCubic = Cubic(0.4, 0, 1, 1);

/// منحنى الـpop: زيادة بسيطة بعد الهدف وبعدها استقرار.
const Cubic motionPopCubic = Cubic(0.34, 1.56, 0.64, 1);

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
    required this.pulse,
    required this.callPulse,
    required this.staggerStep,
    required this.popCurve,
    required this.exitCurve,
    required this.pressedScale,
    this.staggerSlide = 0.04,
    this.enterCurve = Curves.easeOutCubic,
    this.pressIn = const Duration(milliseconds: 100),
    this.locked = false,
  });

  final Duration fast;
  final Duration normal;
  final Duration slow;
  final Duration skeleton;
  final Curve standardCurve;
  final Curve emphasizedCurve;
  final Curve decelerateCurve;

  /// دورة نبضة خفيفة في الخلفية (نقطة «متصل»، عنصر بينتظر).
  final Duration pulse;

  /// دورة نبضة زر المكالمة الواردة.
  final Duration callPulse;

  /// الفرق بين ظهور عنصر والتالي في قايمة بتظهر بالتتابع.
  final Duration staggerStep;

  /// منحنى الظهور المفاجئ (pop) — بيرجع شوية لورا قبل ما يستقر.
  final Curve popCurve;

  /// منحنى الخروج — بيبدأ سريع ويهدى في الآخر.
  final Curve exitCurve;

  /// نسبة تصغير العنصر وهو مضغوط.
  final double pressedScale;

  /// مسافة انزلاق الصف وهو داخل بالتتابع، كنسبة من ارتفاعه (0.04 = ٤٪).
  /// كانت رقم مكتوب في stagger_in.dart.
  final double staggerSlide;

  /// منحنى الدخول: easeOutCubic — بيبدأ سريع ويقف بهدوء.
  final Curve enterCurve;

  /// مدة استجابة الضغط: الزرار بيصغر لـ[pressedScale] في 100ms من لحظة
  /// ما الصباع تنزل، مش بعد ما الحركة تخلص. أقصر من [fast] عشان الإحساس
  /// يبقى «الزرار رد عليّ» مش «الزرار بيعمل أنيميشن».
  final Duration pressIn;

  /// مفتاح قفل الحركة: true يعني كل المدد صفر وكل المنحنيات linear.
  final bool locked;

  static const AppMotion base = AppMotion(
    // المدد الغالبة في الـAPK: 150 (21 ريسورس) و200 (27) و300 (16).
    fast: Duration(milliseconds: 150),
    normal: Duration(milliseconds: 200),
    slow: Duration(milliseconds: 300),
    skeleton: Duration(milliseconds: 1200),
    // المنحنيات الخمسة اللي الـAPK بيستخدمها: linear / decelerate /
    // accelerate / emphasized / fast_out_slow_in. المعيار عند أندرويد هو
    // fast_out_slow_in، والمؤكَّد (emphasized) منحنى ماتيريال بيسيطر على
    // أول 20% من الزمن.
    standardCurve: Curves.fastOutSlowIn,
    emphasizedCurve: Cubic(0.2, 0.0, 0.0, 1.0),
    decelerateCurve: Curves.decelerate,
    pulse: Duration(milliseconds: 900),
    callPulse: Duration(milliseconds: 1600),
    staggerStep: Duration(milliseconds: 20),
    popCurve: Cubic(0.34, 1.56, 0.64, 1.0),
    exitCurve: Cubic(0.4, 0, 1, 1),
    pressedScale: 0.97,
    pressIn: Duration(milliseconds: 100),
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
    pulse: Duration.zero,
    callPulse: Duration.zero,
    staggerStep: Duration.zero,
    popCurve: Curves.linear,
    exitCurve: Curves.linear,
    pressedScale: 1,
    staggerSlide: 0,
    enterCurve: Curves.linear,
    pressIn: Duration.zero,
    locked: true,
  );

  /// كل المدد اللي الشاشات بتستخدمها، في مكان واحد للاختبار والتدقيق.
  List<Duration> get durations => <Duration>[
        fast,
        pressIn,
        normal,
        slow,
        skeleton,
        staggerStep,
      ];

  /// كل المنحنيات اللي الشاشات بتستخدمها.
  List<Curve> get curves => <Curve>[
        standardCurve,
        emphasizedCurve,
        decelerateCurve,
        enterCurve,
        exitCurve,
        popCurve,
      ];

  Map<String, Object> toMap() => <String, Object>{
        'fast': fast,
        'normal': normal,
        'slow': slow,
        'skeleton': skeleton,
        'standardCurve': standardCurve,
        'emphasizedCurve': emphasizedCurve,
        'decelerateCurve': decelerateCurve,
        'pulse': pulse,
        'callPulse': callPulse,
        'staggerStep': staggerStep,
        'popCurve': popCurve,
        'exitCurve': exitCurve,
        'pressedScale': pressedScale,
        'staggerSlide': staggerSlide,
        'enterCurve': enterCurve,
        'pressIn': pressIn,
        'locked': locked,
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
    Duration? pulse,
    Duration? callPulse,
    Duration? staggerStep,
    Curve? popCurve,
    Curve? exitCurve,
    double? pressedScale,
    double? staggerSlide,
    Curve? enterCurve,
    Duration? pressIn,
    bool? locked,
  }) {
    return AppMotion(
      fast: fast ?? this.fast,
      normal: normal ?? this.normal,
      slow: slow ?? this.slow,
      skeleton: skeleton ?? this.skeleton,
      standardCurve: standardCurve ?? this.standardCurve,
      emphasizedCurve: emphasizedCurve ?? this.emphasizedCurve,
      decelerateCurve: decelerateCurve ?? this.decelerateCurve,
      pulse: pulse ?? this.pulse,
      callPulse: callPulse ?? this.callPulse,
      staggerStep: staggerStep ?? this.staggerStep,
      popCurve: popCurve ?? this.popCurve,
      exitCurve: exitCurve ?? this.exitCurve,
      pressedScale: pressedScale ?? this.pressedScale,
      staggerSlide: staggerSlide ?? this.staggerSlide,
      enterCurve: enterCurve ?? this.enterCurve,
      pressIn: pressIn ?? this.pressIn,
      locked: locked ?? this.locked,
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
      pulse: _lerpDuration(pulse, other.pulse, t),
      callPulse: _lerpDuration(callPulse, other.callPulse, t),
      staggerStep: _lerpDuration(staggerStep, other.staggerStep, t),
      popCurve: t < 0.5 ? popCurve : other.popCurve,
      exitCurve: t < 0.5 ? exitCurve : other.exitCurve,
      pressedScale: lerpDouble(pressedScale, other.pressedScale, t)!,
      staggerSlide: lerpDouble(staggerSlide, other.staggerSlide, t)!,
      enterCurve: t < 0.5 ? enterCurve : other.enterCurve,
      pressIn: _lerpDuration(pressIn, other.pressIn, t),
      locked: t < 0.5 ? locked : other.locked,
    );
  }
}

/// مهل العرض: قد إيه حاجة بتفضل ظاهرة (حالة، توست، تمييز، استقرار بصري).
///
/// دي مش حركة. مفتاح تقليل الحركة بيوقف الانتقالات والنبض، لكنه ما بيغيّرش
/// قد إيه الحالة بتفضل معروضة ولا قد إيه التوست بيفضل على الشاشة. عشان كده
/// القيم دي في توكن مستقل عن [AppMotion] وبتفضل زي ما هي مهما كان المفتاح.
@immutable
class AppTiming {
  const AppTiming({
    this.storyText = const Duration(seconds: 5),
    this.storyImage = const Duration(seconds: 7),
    this.highlightHold = const Duration(milliseconds: 600),
    this.toastHold = const Duration(milliseconds: 2500),
    this.resultHold = const Duration(seconds: 3),
    this.stripHold = const Duration(milliseconds: 2500),
    this.settleHold = const Duration(milliseconds: 900),
    this.dayPillHold = const Duration(milliseconds: 1400),
  });

  /// مدة عرض الحالة النصية قبل ما تتقدم لوحدها.
  final Duration storyText;

  /// مدة عرض حالة الصورة/الفيديو.
  final Duration storyImage;

  /// قد إيه التمييز بيفضل ظاهر بعد القفز لرسالة (أو بعد إشارة).
  final Duration highlightHold;

  /// قد إيه شريط صغير (توست/سنيك بار) بيفضل قبل ما يختفي.
  final Duration toastHold;

  /// مهلة نتيجة إجراء (سنيك بار «تم/تعذّر» بعد فحص أو تحديث): أطول من
  /// [toastHold] لأن السطر جملة كاملة محتاجة تتقرا، مش كلمة تأكيد.
  final Duration resultHold;

  /// ثبات الشريط الداخلي قبل ما يخرج لوحده.
  final Duration stripHold;

  /// زمن الاستقرار البصري بعد تحديث لايف (رسالة اتغيرت في مكانها، زي
  /// «رسالة محذوفة»): المحادثة بتستنى قد ده قبل ما تعرض الحالة النهائية،
  /// عشان الفقاعة ما ترفرفش بين شكلين. مش حركة — مهلة.
  final Duration settleHold;

  /// قد إيه بيّلة اليوم بتفضل ظاهرة في هيدر المحادثة بعد آخر سكرول، قبل
  /// ما تتلاشى بهدوء. مش حركة — مهلة، فمش متأثرة بمفتاح الحركة.
  final Duration dayPillHold;

  /// القيم المعتمدة — ثابتة ومش متأثرة بمفتاح الحركة.
  static const AppTiming base = AppTiming();

  /// كل المهل في مكان واحد للاختبار والتدقيق.
  List<Duration> get holds => <Duration>[
        storyText,
        storyImage,
        highlightHold,
        toastHold,
        resultHold,
        stripHold,
        settleHold,
        dayPillHold,
      ];
}

/// اختصارات مطبوعة على BuildContext بتقرأ التوكنز من ثيم التطبيق.
///
/// لو الودجت اترسمت بره الثيم (حوار مخصص أو شجرة اختبار) بترجع القيم
/// الافتراضية بدل ما تقع: سقوط صامت مقصود ومكتوب هنا، مش استثناء بيترمي.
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

  AppSpacing get spacing => _ext(AppSpacing.base);
  AppRadii get radii => _ext(AppRadii.base);
  AppShadows get shadows => _ext(AppShadows.fromColor(
        colors.shadowColor,
        isDark: Theme.of(this).brightness == Brightness.dark,
        accentGold: colors.accentGold,
      ));
  AppSizes get sizes => _ext(AppSizes.base);
  AppMotion get motion => _ext(AppMotion.base);

  /// مهل العرض — مستقلة عن مفتاح الحركة، عشان تقليل الحركة ما يغيّرش
  /// قد إيه حاجة بتفضل ظاهرة.
  AppTiming get timing => AppTiming.base;

  /// نمط نص رسالة المحادثة: مقاس `AppTypography.message` (16) وعيلته من
  /// الثيم المحلي. شاشة المحادثة بتحوّل الـTextTheme لـNoto Naskh Arabic
  /// (خط واتساب العربي على أندرويد)، فالمكوّنات اللي جواها بتترسم بنفس الخط
  /// من غير ما حد يكتب اسم عيلة في الشاشة.
  TextStyle get chatMessageText => typography.message.copyWith(
        fontFamily: texts.bodyLarge?.fontFamily,
        fontFamilyFallback: texts.bodyLarge?.fontFamilyFallback,
      );

  /// سطر الوقت/الحالة في الفقاعة (11.5) بنفس وراثة العيلة.
  TextStyle get chatMetaText => typography.badge.copyWith(
        fontFamily: texts.bodyLarge?.fontFamily,
        fontFamilyFallback: texts.bodyLarge?.fontFamilyFallback,
      );
}

/// ارتفاعات Material (ظل القوائم والحوارات).
///
/// القيم دي مش ظل مرسوم في التصميم، هي رقم `elevation` اللي Material بيحسب
/// بيه ظله؛ بنسميه هنا عشان الشاشة ما تكتبش رقم.
abstract final class Elevations {
  /// قائمة منبثقة (`showMenu` / `PopupMenuButton`).
  static const double menu = 8;
}

/// مقاسات نص صغيرة بتحتاجها شاشات مش مغطاة بتوكنز [AppTypography].
///
/// القيم هي نفس الأرقام اللي كانت مكتوبة في الشاشات، فمفيش تغيير بصري؛
/// الاسم بقى في ملف الإعداد بدل ما يتكرر رقم في كل شاشة.
abstract final class TypeSizes {
  static const double s13 = 13;
  static const double s14 = 14;
  static const double s15 = 15;
  static const double s16 = 16;
}

/// ألوان أيقونات ورقة المرفقات الثمانية.
///
/// في واتساب كل عنصر في ورقة المرفقات ليه أيقونة مصمتة بلونه، واللون جزء
/// من التعرّف على العنصر (مش زينة). القيم دي **مش** في [AppColors] عن قصد:
/// دول ألوان علامات على أيقونات صغيرة، ثابتة في الداكن والفاتح، ومش ألوان
/// واجهة بتتغيّر مع الثيم — وزيادتهم في [AppColors] كانت هتجبر كل باليت
/// (waDark / waOled / imperialOled) يمرّر ٨ ألوان جديدة مالهاش لازمة هناك.
abstract final class AttachColors {
  static const Color document = Color(0xFF7F66FF);
  static const Color gallery = Color(0xFFE5426E);
  static const Color camera = Color(0xFFFF3B5C);
  static const Color audio = Color(0xFFF0A32E);
  static const Color contact = Color(0xFF3B7DFF);
  static const Color poll = Color(0xFF00A884);
  static const Color event = Color(0xFF6C63FF);
  static const Color sticker = Color(0xFF34C759);
}

/// مقاسات شاشة الكاميرا.
abstract final class CameraMetrics {
  /// عرض كبسولة «صورة / فيديو» — نفس عرض كبسولة وضع لوحة الملصقات
  /// (`StickerPanelMetrics.modePillWidth`)، فالاثنين بيقروا بنفس الشكل.
  static const double modePillWidth = 220;
}

/// لون أيقونة فوق خلفية ملوّنة (تايل الكاميرا، دائرة اتصال، زر ملصق).
///
/// أبيض صريح ثابت في كل الباليتات: المقصود هو أقصى تباين على خلفية ملوّنة،
/// مش لون واجهة بيتغيّر مع الثيم — عشان كده مش من `AppTheme`.
abstract final class IconInk {
  static const Color onColor = Color(0xFFFFFFFF);
}

/// توكنز تأثيرات `lib/fx`.
///
/// دي مش ألوان واجهة: طبقات ضوء بترسم **فوق** أي لون (شعاع لامع على شريط
/// التقدّم، توهّج على حافة). الباليتة ما بتغطيهاش لأنها بتتغيّر مع الثيم،
/// والضوء لازم يفضل نفس الضوء.
abstract final class FxTokens {
  /// شعاع اللمعان الأبيض اللي بيمشي على شريط التقدّم.
  static const Color beam = Color(0xFFFFFFFF);
}

/// مهل عرض على الشاشة: قد إيه حاجة تفضل ظاهرة، وقد إيه نستنى قبل خطوة
/// عرض تالية. الحركة نفسها (منحنيات ومدد انتقال) في `WaMotion`.
abstract final class Dwell {
  /// تأخير قصير بعد قفل لوحة قبل فتح الشاشة اللي بعدها.
  static const Duration afterSheetClose = Duration(milliseconds: 120);

  /// استنى الـlayout يستقر قبل التمرير (بعد فتح الكيبورد أو قايمة).
  static const Duration layoutSettle = Duration(milliseconds: 320);

  /// استنى رجوع منتقي الملفات في الويب.
  static const Duration pickerReturn = Duration(milliseconds: 300);

  /// مدة ظهور تلميح فوق الكومبوزر.
  static const Duration hint = Duration(seconds: 8);

  /// تجميع إشارات تغيير صف المحادثة قبل قراءته.
  ///
  /// كل إشارة كانت بتعمل قراءة `chat_list` لوحدها: قياس ٢ يناير على الويب
  /// إن شات مفتوح واحد طلّع **١٠ قراءات** لقايمة المحادثة في ٦٫٥ ثانية.
  static const Duration chatChangeCoalesce = Duration(milliseconds: 400);

  /// مدة ظهور تنبيه الكاميرا.
  static const Duration notice = Duration(milliseconds: 2500);

  /// مدة ظهور رسالة خطأ إجراء.
  static const Duration error = Duration(seconds: 6);

  /// نافذة تجميع إشارات `seq` الجاية من الريالتايم: تتجمّع في نداء واحد
  /// بدل نداء شبكة لكل رسالة.
  static const Duration signalBatch = Duration(milliseconds: 60);

  /// تأخير الشغل المؤجّل بعد أول فريم في شاشة المحادثة (المثبتة والنجوم
  /// والأعلام والاشتراكات) عشان ما يزاحمش استعلام الرسايل.
  static const Duration deferredWork = Duration(milliseconds: 250);
}

/// مقاسات نص بتتكتب جوه `TextStyle` مبني يدويًا (مش من `AppTypography`).
///
/// نفس أرقام `AppTypography.standard()` بالظبط — الاسم بالمقاس عشان السطر
/// يفضل مقروء، والقيمة تفضل في مكان واحد.
abstract final class FontSizes {
  static const double s10 = 10;
  static const double s12 = 12;
  static const double s13 = 13;
  static const double s14 = 14;
  static const double s16 = 16;
  static const double s17 = 17;
}

/// هوامش وحشوة فقاعة الرسالة — من قياس الـAPK.
///
/// الوارد ١٩ بداية / ١٢ نهاية، والصادر ١٢ بداية / ١٥ نهاية. الفجوة بين
/// رسالتين من نفس المرسل ٢.٥، وبين مرسلين مختلفين ٩، والحشوة الداخلية ٤.
abstract final class BubbleMetrics {
  static const double incomingStart = 19;
  static const double outgoingStart = 12;
  static const double outgoingEnd = 15;
  static const double incomingEnd = 12;
  static const double sameSenderGap = 2.5;
  static const double otherSenderGap = 9;
  static const double innerPad = 4;
}
