import 'package:flutter/material.dart';

import 'chat_colors.dart';

/// الباليت الواحدة اللي كل الشاشات بتقرا منها.
///
/// الفكرة: كل لون في التطبيق بييجي من هنا، والشكل كله بيتغيّر من بريست
/// واحد. الشاشات ما بتعرفش اسم بريست ولا لون خام — بتقرا `context.p.bg`
/// أو `context.p.bubbleOut` وخلاص.
///
/// الألوان دي مطابقة لواتساب: نفس قيم bg/surface/elevated/فقاعات/تيك،
/// عشان الفرق بين شاشتنا وشاشته يبقى في التخطيط مش في اللون.
@immutable
class AppPalette extends ThemeExtension<AppPalette> {
  const AppPalette({
    required this.name,
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.elevated,
    required this.bubbleOut,
    required this.bubbleIn,
    required this.accent,
    required this.accentSoft,
    required this.gold,
    required this.danger,
    required this.divider,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.reactionBg,
    required this.tickRead,
    required this.tickSent,
    required this.scrim,
    this.doodle = false,
    this.metaOut,
    this.metaIn,
    this.dateChip,
    this.bubbleOutText,
    this.bar,
    this.field,
  });

  /// اسم البريست اللي بيتخزن في التفضيلات.
  final String name;
  final Brightness brightness;

  final Color bg;
  final Color surface;
  final Color elevated;
  final Color bubbleOut;
  final Color bubbleIn;
  final Color accent;
  final Color accentSoft;
  final Color gold;
  final Color danger;
  final Color divider;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color reactionBg;
  final Color tickRead;
  final Color tickSent;
  final Color scrim;

  /// وقت الرسالة وتكاتها على الفقاعة الصادرة (الخضرا).
  ///
  /// على #005C4B الرمادي الهادي #8696A0 بيبقى تباينه ضعيف، فواتساب
  /// بيستخدم درجة أفتح مشتقة من نفس العائلة. لو `null` بياخد
  /// [textSecondary] (سلوك الباليتات القديمة).
  final Color? metaOut;

  /// وقت الرسالة على الفقاعة الواردة.
  final Color? metaIn;

  /// خلفية شارة التاريخ. واتساب بيغمّقها عن الفقاعة الواردة (#182229).
  final Color? dateChip;

  /// لون نص الفقاعة الصادرة لما تبقى فاتحة (باليت ذهبي: فقاعة كريمي).
  /// `null` = نفس [textPrimary].
  final Color? bubbleOutText;

  /// سطح بارات الشات (الهيدر والكومبوزر). `null` = [surface].
  /// الباليت اللي عايزة البارات تتلوّن معاها تحطّه.
  final Color? bar;

  /// حقل الكتابة جوه الكومبوزر. `null` = [elevated].
  final Color? field;

  /// صندوق الاقتباس: أسود ٢٠٪ فوق الفقاعة نفسها، مش لون مصمت — عشان
  /// يبان بنفس الدرجة على الفقاعة الصادرة والواردة زي واتساب.
  static const Color _quoteOverlay = Color(0x33000000);


  /// نقش رموز باهت على خلفية الشات.
  ///
  /// مفتوح في waDark (خلفية #0B141A، شفافية [Sizes.doodleAlphaDark])،
  /// ومقفول في البريستات اللي خلفيتها أسود صافي (waOled وimperialOled)
  /// عشان الأسود الخالص ما يتنقّطش.
  final bool doodle;

  /// واتساب داكن كلاسيكي — طبق الأصل.
  static const AppPalette waDark = AppPalette(
    name: 'waDark',
    brightness: Brightness.dark,
    bg: Color(0xFF0B141A),
    surface: Color(0xFF121B22),
    elevated: Color(0xFF1F2C34),
    bubbleOut: Color(0xFF005C4B),
    bubbleIn: Color(0xFF202C33),
    accent: Color(0xFF00A884),
    accentSoft: Color(0x2800A884),
    gold: Color(0xFFD4AF37),
    danger: Color(0xFFF15C6D),
    divider: Color(0x268696A0),
    textPrimary: Color(0xFFE9EDEF),
    textSecondary: Color(0xFF8696A0),
    textMuted: Color(0xFF667781),
    reactionBg: Color(0xFF1F2C34),
    tickRead: Color(0xFF53BDEB),
    tickSent: Color(0xFFA6C4BE),
    scrim: Color(0x99000000),
    doodle: true,
    metaOut: Color(0xFFA6C4BE),
    metaIn: Color(0xFF8696A0),
    dateChip: Color(0xFF182229),
    bar: Color(0xFF202C33),
    // حقل الكتابة: أبيض 10% فوق خلفية الشات (#1AFFFFFF) من colors-night
    // 0x7f060631 — مش رمادي مصمت.
    field: Color(0x1AFFFFFF),
  );

  /// واتساب OLED — أسود صافي للشاشات اللي بتوفر طاقة.
  static const AppPalette waOled = AppPalette(
    name: 'waOled',
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF0B0E11),
    elevated: Color(0xFF14191F),
    bubbleOut: Color(0xFF0A3D32),
    bubbleIn: Color(0xFF161B21),
    accent: Color(0xFF21C063),
    accentSoft: Color(0x2621C063),
    gold: Color(0xFFD4AF37),
    danger: Color(0xFFFF4D5A),
    divider: Color(0x1FFFFFFF),
    textPrimary: Color(0xFFF1F4F7),
    textSecondary: Color(0xFF8D98A3),
    textMuted: Color(0xFF5D6771),
    reactionBg: Color(0xFF1A2128),
    tickRead: Color(0xFF4CC9FF),
    tickSent: Color(0xFF8D98A3),
    scrim: Color(0xB3000000),
    doodle: false,
  );

  /// الإمبراطور — OLED بسيان وذهبي خفيف.
  static const AppPalette imperialOled = AppPalette(
    name: 'imperialOled',
    brightness: Brightness.dark,
    bg: Color(0xFF030306),
    surface: Color(0xFF0A0F14),
    elevated: Color(0xFF131B24),
    bubbleOut: Color(0xFF0C2A27),
    bubbleIn: Color(0xFF111822),
    accent: Color(0xFF18D2A6),
    accentSoft: Color(0x2418D2A6),
    gold: Color(0xFFD4AF37),
    danger: Color(0xFFFF4D5A),
    divider: Color(0x17FFFFFF),
    textPrimary: Color(0xFFF3F6FA),
    textSecondary: Color(0xFF8C99A8),
    textMuted: Color(0xFF5D6A78),
    reactionBg: Color(0xFF151E28),
    tickRead: Color(0xFF28E0FF),
    tickSent: Color(0xFF8C99A8),
    scrim: Color(0xB8000000),
    doodle: false,
  );

  /// باليت ذهبي: نفس سلّم واتساب بالترتيب، والأخضر اتحوّل لذهبي بنفس
  /// الـL* (المصدر: تقرير المسح، قسم ColorSeeds/الاقتراح المشتق).
  ///
  /// الفقاعة الصادرة فاتحة (كريمي #FFF1C3) مش ذهبي غامق: النص الغامق عليها
  /// هو اللي بيخلّي الشات مقروء، وده اللي واتساب بيعمله في الوضع الفاتح.
  static const AppPalette golden = AppPalette(
    name: 'golden',
    brightness: Brightness.dark,
    bg: Color(0xFF0B141A),
    surface: Color(0xFF111B21),
    elevated: Color(0xFF20272B),
    bubbleOut: Color(0xFFFFF1C3),
    bubbleIn: Color(0xFF20272B),
    accent: Color(0xFFAE9140),
    accentSoft: Color(0x28AE9140),
    gold: Color(0xFFD4AF37),
    danger: Color(0xFFF15C6D),
    divider: Color(0x268696A0),
    textPrimary: Color(0xFFE9EDEF),
    textSecondary: Color(0xFF8696A0),
    textMuted: Color(0xFF667781),
    reactionBg: Color(0xFF20272B),
    tickRead: Color(0xFF846F32),
    tickSent: Color(0xFF846F32),
    scrim: Color(0x99000000),
    doodle: false,
    metaOut: Color(0xFF6B5A28),
    metaIn: Color(0xFF8696A0),
    dateChip: Color(0xFF182229),
    bubbleOutText: Color(0xFF1A1508),
    // بارات ذهبية: مشتق من الحاوية 50421B بدرجة أغمق عشان الهيدر ما يبقاش
    // أفتح من الفقاعات.
    bar: Color(0xFF241E0E),
    field: Color(0xFF322A15),
  );

  /// كل البريستات المتاحة، بترتيب العرض.
  static const List<AppPalette> presets = <AppPalette>[
    waDark,
    golden,
    waOled,
    imperialOled,
  ];

  static AppPalette byName(String? name) {
    for (final AppPalette p in presets) {
      if (p.name == name) return p;
    }
    return waDark;
  }

  /// الجسر الوحيد بين الباليت وبين الشاشات اللي بتقرا AppChatColors.
  ///
  /// كل شاشة في التطبيق بتقرا AppChatColors بالفعل، فبدل ما نعيد كتابة
  /// 63 شاشة بنمرّر الباليت من هنا مرة واحدة. أي لون مش في الباليت
  /// بيتحسب منها (مثلاً خلفية الاقتباس الصادر = فقاعة الصادر مغمّقة).
  AppChatColors toChatColors() {
    return AppChatColors(
      chatBackground: bg,
      incomingBubble: bubbleIn,
      outgoingBubble: bubbleOut,
      incomingText: textPrimary,
      outgoingText: bubbleOutText ?? textPrimary,
      secondaryText: textSecondary,
      incomingTime: metaIn ?? textMuted,
      outgoingTime: metaOut ?? textSecondary,
      statusSent: tickSent,
      statusDelivered: tickSent,
      statusRead: tickRead,
      dateChipBg: dateChip ?? elevated,
      dateChipText: textSecondary,
      quoteInBg: _quoteOverlay,
      quoteInBar: accent,
      quoteInSender: accent,
      quoteInBody: textSecondary,
      quoteOutBg: _quoteOverlay,
      quoteOutBar: accent,
      quoteOutSender: accent,
      quoteOutBody: textPrimary,
      reactionBg: reactionBg,
      reactionBorder: divider,
      reactionText: textPrimary,
      reactionSelectedBg: accentSoft,
      reactionSelectedBorder: accent,
      reactionSelectedText: accent,
      topBarBg: bar ?? surface,
      inputBarBg: bar ?? surface,
      barDivider: divider,
      inputFieldBg: field ?? elevated,
      inputFieldBorder: divider,
      inputIcon: textSecondary,
      sendBtnBg: accent,
      sendBtnIcon: bg,
      topBarIcon: textPrimary,
      online: accent,
      // واتساب ماعندهوش ظل على الفقاعة: الفصل باللون بس.
      bubbleShadow: const <BoxShadow>[],
      groupSenderColors: const <Color>[
        Color(0xFF53BDEB),
        Color(0xFFF1A81B),
        Color(0xFFB98BE8),
        Color(0xFF6BCB77),
        Color(0xFFFF8A65),
        Color(0xFF4DD0E1),
      ],
    );
  }

  @override
  AppPalette copyWith({
    String? name,
    Brightness? brightness,
    Color? bg,
    Color? surface,
    Color? elevated,
    Color? bubbleOut,
    Color? bubbleIn,
    Color? accent,
    Color? accentSoft,
    Color? gold,
    Color? danger,
    Color? divider,
    Color? textPrimary,
    Color? textSecondary,
    Color? textMuted,
    Color? reactionBg,
    Color? tickRead,
    Color? tickSent,
    Color? scrim,
    Color? metaOut,
    Color? metaIn,
    Color? dateChip,
  }) =>
      AppPalette(
        name: name ?? this.name,
        brightness: brightness ?? this.brightness,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        elevated: elevated ?? this.elevated,
        bubbleOut: bubbleOut ?? this.bubbleOut,
        bubbleIn: bubbleIn ?? this.bubbleIn,
        accent: accent ?? this.accent,
        accentSoft: accentSoft ?? this.accentSoft,
        gold: gold ?? this.gold,
        danger: danger ?? this.danger,
        divider: divider ?? this.divider,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        textMuted: textMuted ?? this.textMuted,
        reactionBg: reactionBg ?? this.reactionBg,
        tickRead: tickRead ?? this.tickRead,
        tickSent: tickSent ?? this.tickSent,
        scrim: scrim ?? this.scrim,
        metaOut: metaOut ?? this.metaOut,
        metaIn: metaIn ?? this.metaIn,
        dateChip: dateChip ?? this.dateChip,
      );

  @override
  AppPalette lerp(ThemeExtension<AppPalette>? other, double t) {
    if (other is! AppPalette) return this;
    return AppPalette(
      name: t < 0.5 ? name : other.name,
      brightness: t < 0.5 ? brightness : other.brightness,
      bg: Color.lerp(bg, other.bg, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      elevated: Color.lerp(elevated, other.elevated, t)!,
      bubbleOut: Color.lerp(bubbleOut, other.bubbleOut, t)!,
      bubbleIn: Color.lerp(bubbleIn, other.bubbleIn, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      gold: Color.lerp(gold, other.gold, t)!,
      danger: Color.lerp(danger, other.danger, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textMuted: Color.lerp(textMuted, other.textMuted, t)!,
      reactionBg: Color.lerp(reactionBg, other.reactionBg, t)!,
      tickRead: Color.lerp(tickRead, other.tickRead, t)!,
      tickSent: Color.lerp(tickSent, other.tickSent, t)!,
      scrim: Color.lerp(scrim, other.scrim, t)!,
      metaOut: Color.lerp(metaOut ?? textSecondary, other.metaOut ?? other.textSecondary, t),
      metaIn: Color.lerp(metaIn ?? textMuted, other.metaIn ?? other.textMuted, t),
      dateChip: Color.lerp(dateChip ?? elevated, other.dateChip ?? other.elevated, t),
    );
  }
}

extension AppPaletteX on BuildContext {
  /// الباليت الحالية. الفallback لـwaDark مش عشان نختار شكل بالغلط،
  /// عشان أي اختبار ويدجت بيبني ويدجت لوحده ما يقعش.
  AppPalette get p =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.waDark;
}
