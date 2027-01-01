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
/// السلوتم التسعة اللي واتساب بيبني منها الثيم — من themes.md (مصفوفة
/// الثيمات: accent / badge / link / bubbleIn / bubbleOut / wallpaper /
/// doodleTint / surface / extra).
///
/// الباليت عندنا فيها أكتر من تسعة (تكات، فاصل، تحذير...) لأن الشاشات
/// محتاجة تفاصيل أكتر، لكن التسعة دول هما اللي بيخلّوا الثيم يبقى ثيم
/// كامل مش نصّه. أي بريست لازم يرجّع التسعة كلهم مش null.
@immutable
class ChatThemeSlots {
  const ChatThemeSlots({
    required this.accent,
    required this.badge,
    required this.link,
    required this.bubbleIn,
    required this.bubbleOut,
    required this.wallpaper,
    required this.doodleTint,
    required this.surface,
    required this.extra,
  });

  final Color accent;
  final Color badge;
  final Color link;
  final Color bubbleIn;
  final Color bubbleOut;
  final Color wallpaper;
  final Color doodleTint;
  final Color surface;
  final Color extra;

  Map<String, Color> get asMap => <String, Color>{
        'accent': accent,
        'badge': badge,
        'link': link,
        'bubbleIn': bubbleIn,
        'bubbleOut': bubbleOut,
        'wallpaper': wallpaper,
        'doodleTint': doodleTint,
        'surface': surface,
        'extra': extra,
      };

  @override
  bool operator ==(Object other) =>
      other is ChatThemeSlots &&
      other.accent == accent &&
      other.badge == badge &&
      other.link == link &&
      other.bubbleIn == bubbleIn &&
      other.bubbleOut == bubbleOut &&
      other.wallpaper == wallpaper &&
      other.doodleTint == doodleTint &&
      other.surface == surface &&
      other.extra == extra;

  @override
  int get hashCode => Object.hash(accent, badge, link, bubbleIn, bubbleOut,
      wallpaper, doodleTint, surface, extra);
}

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
    this.doodleAlpha,
    this.metaOut,
    this.metaIn,
    this.dateChip,
    this.dateChipText,
    this.bubbleOutText,
    this.bar,
    this.field,
    this.header,
    this.sendButton,
    this.sendButtonIcon,
    this.badge,
    this.link,
    this.wallpaper,
    this.doodleTint,
    this.extra,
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

  /// خلفية شارة التاريخ. واتساب بيغمّقها عن الفقاعة الواردة (#181F23).
  final Color? dateChip;

  /// لون نص شارة التاريخ (#8A969C في الغامق). `null` = [textSecondary].
  final Color? dateChipText;

  /// لون نص الفقاعة الصادرة لما تبقى فاتحة (باليت ذهبي: فقاعة كريمي).
  /// `null` = نفس [textPrimary].
  final Color? bubbleOutText;

  /// سطح بارات الشات (الهيدر والكومبوزر). `null` = [surface].
  /// الباليت اللي عايزة البارات تتلوّن معاها تحطّه.
  final Color? bar;

  /// حقل الكتابة جوه الكومبوزر. `null` = [elevated].
  final Color? field;

  /// خلفية الهيدر. `null` = [surface] عند شفافية البار.
  final Color? header;

  /// لون زر الكومبوزر الواحد (مايك/إرسال). `null` = [accent].
  final Color? sendButton;

  /// لون أيقونة زر الكومبوزر. `null` = خلفية التطبيق.
  final Color? sendButtonIcon;

  /// شارة العدّاد (رسايل غير مقروءة). `null` = [accent]، وده اللي واتساب
  /// بيعمله في أغلب الثيمات.
  final Color? badge;

  /// لون اللينكات جوه الرسايل. `null` = [tickRead].
  final Color? link;

  /// خلفية الشات (الورق). `null` = [bg].
  final Color? wallpaper;

  /// لون النقش فوق الورق. `null` = أبيض بشفافية [doodle] الهادية.
  final Color? doodleTint;

  /// سطح إضافي للثيم (رؤوس الأقسام والشرائط). `null` = [elevated].
  final Color? extra;

  /// صندوق الاقتباس: أسود ٢٠٪ فوق الفقاعة نفسها، مش لون مصمت — عشان
  /// خلفية صندوق الاقتباس فوق الفقاعة.
  ///
  /// كان أسود ١٣٪ (0x22000000) — مقاس من لقطة المستخدم على الفقاعة
  /// الصادرة. المشكلة إنه فوق **الفقاعة الواردة** (#202C33، وهي أغمق من
  /// فقاعة واتساب بكتير) التغميق مش بيطلّع فرق: أقصى حاجة توصله 1.26:1
  /// حتى بشفافية ٤٧٪، لأن الفقاعة أصلاً عند حد الأسود. المقاس كان
  /// **1.08:1** — بلوك الاقتباس مكانش بيبان كسطح خالص.
  ///
  /// الحل: نفتّح بدل ما نغمّق. أبيض ١٨٪ بيدّي 1.79:1 على الوارد و1.55:1
  /// على الصادر — الاتنين فوق 1.5، والاتنين لسه خفيفين ومش بيزاحموا النص.
  ///
  /// **ده اختيارنا مش مطابقة:** واتساب بيغمّق (مقيس: #134D37 → #134333)،
  /// وده شغال عنده لأن فقاعته أفتح. مفيش قيمة موثّقة لبلوك الاقتباس في
  /// الداكن (design-tokens.md §9).
  static const Color _quoteOverlay = Color(0x2EFFFFFF);

  /// نقش رموز باهت على خلفية الشات.
  ///
  /// مفتوح في waDark (خلفية #0B141A، شفافية [Sizes.doodleAlphaDark])،
  /// ومقفول في البريستات اللي خلفيتها أسود صافي (waOled وimperialOled)
  /// عشان الأسود الخالص ما يتنقّطش.
  final bool doodle;

  /// شفافية النقش. `null` = القيمة الافتراضية ([Sizes.doodleAlphaDark]).
  ///
  /// الباليتات الأغمق من واتساب محتاجة نقش أخف: نفس نسبة الأبيض على
  /// خلفية أغمق بتبان أقوى، فالنقش بيطغى على المحتوى.
  final double? doodleAlpha;

  /// واتساب داكن كلاسيكي — طبق الأصل.
  static const AppPalette waDark = AppPalette(
    name: 'waDark',
    brightness: Brightness.dark,
    // الثيم الداكن الجديد لواتساب (٢٠٢٦): فحمي محايد، مش أخضر مسوّد.
    // الأرقام دي مقاسة من لقطتين للمستخدم على واتساب الحقيقي (1080x2400):
    // الخلفية #0B1014، الهيدر #1F2C34، الوارد #242626، حقل الكتابة #222D33.
    //
    // قبل كده كنا على #0B141A و#005C4B — وده كان صح على لقطة **قديمة**
    // (واتساب غيّر الباليت)، وده اللي كان بيخلّي الشكل «أخضر مسوّد» مش
    // زي اللي على جهازه.
    //
    // ٢٧/١٢: فقاعة الصادر = **#134433** (المرجع في
    // `docs/wa-reference/design-tokens.md` §١٠، ومقاسة على جهاز عبدالله:
    // median على ١٠٤٦٧ بكسل = نفس القيمة).
    //
    // ليه مش #134D37 (اللي كان هنا): الرقم ده **مش قيمة مركّبة** — هو
    // `#144D37` نفسها مكتوبة بالغلط، لأن G = 0x4D هو الأساس الخام **قبل**
    // الـalpha. التركيب الصح للأساس `#144D37` بـalpha ٠٫٨٥ فوق كانفاس
    // واتساب الدارك `#0B141A`:
    //   R: 0.85x0x14 + 0.15x0x0B = 19.5 → 0x13
    //   G: 0.85x0x4D + 0.15x0x14 = 68.4 → 0x44
    //   B: 0.85x0x37 + 0.15x0x1A = 50.7 → 0x33
    //   = #134433
    // و#0B1014 اللي كان مكتوب فوق كخلفية غلط كمان؛ الصح #0B141A.
    // الاختبار: test/theme/outgoing_bubble_color_test.dart
    // لو جهاز عبدالله طلع رقم تاني في لقطة جديدة، ساعتها نغيّر — مش قبلها.
    bg: Color(0xFF0B1014),
    surface: Color(0xFF0B1014),
    elevated: Color(0xFF1F272A),
    bubbleOut: Color(0xFF134433),
    bubbleIn: Color(0xFF242626),
    // أخضر واتساب ٢٠٢٦: #21C063 (مقاس من زرار المايك في لقطة المستخدم).
    // كان #00A884 — تركوازي قديم.
    accent: Color(0xFF21C063),
    accentSoft: Color(0x2821C063),
    gold: Color(0xFFD4AF37),
    // ٤.٤٢:١ على الكارت — فتّحناه شوية.
    danger: Color(0xFFF56071),
    divider: Color(0x268696A0),
    textPrimary: Color(0xFFE9EDEF),
    // 4.39:1 على ومضة «غير مقروء» (#0E352E) كانت أقل من 4.5 — فتّحناه
    // لـ#8E9EA8: 4.85:1 على الومضة و6.92:1 على السطح.
    textSecondary: Color(0xFF8E9EA8),
    textMuted: Color(0xFF667781),
    reactionBg: Color(0xFF1F2C34),
    tickRead: Color(0xFF53BDEB),
    tickSent: Color(0xFFA1B8AF),
    scrim: Color(0x99000000),
    doodle: true,
    // الوقت فوق الأخضر: مقاس من سكرين شوت المستخدم = #85B6B3 بعد ضغط
    // JPEG (الحد الحاد بيغمّق)، فالقيمة النضيفة أقرب لـ#8FAEA2. قبل كده
    // كان #A6C4BE — أفتح وأخضر من اللي واتساب بيرسمه.
    metaOut: Color(0xFFA1B8AF),
    metaIn: Color(0xFF8A969C),
    // شريحة التاريخ — (ي): خلفية #1D1F1F ونص أبيض بشفافية ٦٠٪.
    dateChip: Color(0xFF1D1F1F),
    dateChipText: Color(0x99FFFFFF),

    // شريط الكتابة شفاف، مع حقل منفصل باللون المقاس.
    bar: Color(0x00000000),
    header: Color(0xFF1F2C34),
    field: Color(0xFF222D33),
    sendButton: Color(0xFF4BA687),
    sendButtonIcon: Color(0xFFFFFFFF),
    badge: Color(0xFF21C063),
    link: Color(0xFF53BDEB),
    wallpaper: Color(0xFF0B1014),
    // نقشة الخلفية: أبيض ٩٪. مقاسة من لقطته: الخلفية (13,18,22) وخط
    // النقشة (33,41,44) → الشفافية (33-11)/(255-11) ≈ 0.09. كانت 4٪
    // (0x0A) فكانت بتختفي تماماً على #0B1014.
    doodleTint: Color(0x17FFFFFF),
    extra: Color(0xFF161717),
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
    // وقت الرسالة على الفقاعات: لازم يعدّي 4.5:1 على الفقاعة نفسها.
    // من غيرهم كان بيرجع لـ`textMuted` ويطلع ٣.٠٠:١ على الواردة.
    metaOut: Color(0xFF95A0AB),
    metaIn: Color(0xFF8D98A3),
    textMuted: Color(0xFF5D6771),
    reactionBg: Color(0xFF1A2128),
    tickRead: Color(0xFF4CC9FF),
    // التيك الرمادي على #0A3D32 كان ٤.١٤:١.
    tickSent: Color(0xFF95A0AB),
    scrim: Color(0xB3000000),
    doodle: false,
    badge: Color(0xFF21C063),
    link: Color(0xFF4CC9FF),
    wallpaper: Color(0xFF000000),
    doodleTint: Color(0x00FFFFFF),
    extra: Color(0xFF101418),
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
    // وقت الرسالة الواردة على #111822 — من غير كده كان ٣.٢٣:١.
    metaIn: Color(0xFF8C99A8),
    textMuted: Color(0xFF5D6A78),
    reactionBg: Color(0xFF151E28),
    tickRead: Color(0xFF28E0FF),
    tickSent: Color(0xFF8C99A8),
    scrim: Color(0xB8000000),
    doodle: false,
    badge: Color(0xFF18D2A6),
    link: Color(0xFF28E0FF),
    wallpaper: Color(0xFF030306),
    doodleTint: Color(0x00FFFFFF),
    extra: Color(0xFF0E141A),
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
    // 4.39:1 على ومضة «غير مقروء» (#0E352E) كانت أقل من 4.5 — فتّحناه
    // لـ#8E9EA8: 4.85:1 على الومضة و6.92:1 على السطح.
    textSecondary: Color(0xFF8E9EA8),
    textMuted: Color(0xFF667781),
    reactionBg: Color(0xFF20272B),
    // علامة القراءة على الفقاعة الكريمي — ٤.٣٣:١ كانت أقل من الحد.
    tickRead: Color(0xFF806B2E),
    // التيك على الفقاعة الكريمي كان ٤.٣٣:١.
    tickSent: Color(0xFF806B2E),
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
    badge: Color(0xFFAE9140),
    link: Color(0xFFD4AF37),
    wallpaper: Color(0xFF0B141A),
    doodleTint: Color(0x00FFFFFF),
    extra: Color(0xFF1A1710),
  );

  /// لوحة الفخامة — مواصفة صاحب المشروع (بروتوكول الليل، UI-01).
  ///
  /// القيم الخمسة اللي في المواصفة **بالظبط**:
  /// خلفية #070A0D · أسطح #11181D · حد 1px #14FFFFFF ·
  /// فقاعة مرسلة #0E2E28 · زمردي #00B58E.
  ///
  /// الباقي مشتق منها مش مخترع: كل درجة سطح أعلى بـ~٧ في السطوع،
  /// والنصوص اتظبطت على أقل سطح بيظهر عليه النص مش على الخلفية.
  /// الزمردي **لمسة** مش خلفية — المواصفة بتقول مايغطّيش أكتر من ١٥٪
  /// من الشاشة، فهو للتيك والبادج والزرار الأساسي بس.
  static const AppPalette luxury = AppPalette(
    name: 'luxury',
    brightness: Brightness.dark,
    bg: Color(0xFF070A0D),
    surface: Color(0xFF11181D),
    elevated: Color(0xFF182229),
    bubbleOut: Color(0xFF0E2E28),
    bubbleIn: Color(0xFF11181D),
    accent: Color(0xFF00B58E),
    accentSoft: Color(0x2800B58E),
    gold: Color(0xFFD4AF37),
    danger: Color(0xFFFF5C6B),
    // حد الـ1px اللي في المواصفة — نفس القيمة، بيستخدم فاصل وحدود.
    divider: Color(0x14FFFFFF),
    textPrimary: Color(0xFFF1F5F6),
    textSecondary: Color(0xFF94A3AA),
    // ٤.٩:١ على الفقاعة المرسلة #0E2E28 (كانت ٤.٠٣ قبل التفتيح).
    metaOut: Color(0xFF7E9A95),
    metaIn: Color(0xFF94A3AA),
    // ٣.٧٠:١ على الخلفية كانت أقل من ٤.٥ — والباليت القديم كان ٤.٠٠:١
    // يعني الجديد نزّلها. #7A8A93 بيعدّي على التلات خلفيات:
    // ٥.٥٦ على #070A0D · ٥.٠٢ على #11181D · ٤.٥٣ على #182229.
    // (الاقتراح #6B7B84 كان بيعدّي على الخلفية بس — ٤.٠٩ على السطح.)
    textMuted: Color(0xFF7A8A93),
    reactionBg: Color(0xFF162027),
    tickRead: Color(0xFF00B58E),
    tickSent: Color(0xFF94A3AA),
    scrim: Color(0xB8000000),
    doodle: true,
    doodleAlpha: 0.04,
    dateChip: Color(0xFF11181D),
    badge: Color(0xFF00B58E),
    link: Color(0xFF35D6B2),
    wallpaper: Color(0xFF070A0D),
    doodleTint: Color(0x0AFFFFFF),
    extra: Color(0xFF0B1116),
  );

  /// كل البريستات المتاحة، بترتيب العرض.
  static const List<AppPalette> presets = <AppPalette>[
    luxury,
    waDark,
    golden,
    waOled,
    imperialOled,
  ];

  static AppPalette byName(String? name) {
    if (name == luxury.name) return luxury;
    for (final AppPalette p in presets) {
      if (p.name == name) return p;
    }
    return luxury;
  }

  /// السلوتم التسعة بترتيب themes.md، مع القيم الافتراضية لأي سلوت
  /// مش متحدد في البريست.
  ChatThemeSlots get slots => ChatThemeSlots(
        accent: accent,
        badge: badge ?? accent,
        link: link ?? tickRead,
        bubbleIn: bubbleIn,
        bubbleOut: bubbleOut,
        wallpaper: wallpaper ?? bg,
        doodleTint: doodleTint ??
            (doodle ? const Color(0x0AFFFFFF) : const Color(0x00FFFFFF)),
        surface: surface,
        extra: extra ?? elevated,
      );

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
      dateChipText: dateChipText ?? textSecondary,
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
      // شارة التفاعل المختارة: لون **معتم** (مش accentSoft الشفاف) عشان
      // تباينها يبقى مضمون فوق أي خلفية، ونصها من نص الواجهة الأساسي.
      reactionSelectedBg: Color.alphaBlend(accentSoft, elevated),
      reactionSelectedBorder: accent,
      reactionSelectedText: textPrimary,
      // الهيدر مش شفاف زي الكومبوزر: في waDark الـ`bar` شفاف تمامًا
      // (بالقصد، عشان النقشة تبان ورا الكبسولة)، وتمريره للهيدر كان بيخلي
      // هيدر أي شاشة مش بتمرّر لون بيتسكرول تحته المحتوى ويعدّي من وراه.
      topBarBg:
          header ?? ((bar != null && bar!.a == 0) ? surface : (bar ?? surface)),
      inputBarBg: bar ?? surface,
      barDivider: divider,
      inputFieldBg: field ?? elevated,
      inputFieldBorder: divider,
      inputIcon: textSecondary,
      sendBtnBg: sendButton ?? accent,
      sendBtnIcon: sendButtonIcon ?? bg,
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
    Color? dateChipText,
    Color? badge,
    Color? link,
    Color? wallpaper,
    Color? doodleTint,
    bool? doodle,
    double? doodleAlpha,
    Color? bubbleOutText,
    Color? bar,
    Color? field,
    Color? header,
    Color? sendButton,
    Color? sendButtonIcon,
    Color? extra,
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
        dateChipText: dateChipText ?? this.dateChipText,
        badge: badge ?? this.badge,
        link: link ?? this.link,
        wallpaper: wallpaper ?? this.wallpaper,
        doodleTint: doodleTint ?? this.doodleTint,
        // `doodle` و`doodleAlpha` كانوا ناقصين من copyWith: أي نسخة
        // معدّلة من باليت كانت بتطفي النقش من غير ما حد يقصد.
        doodle: doodle ?? this.doodle,
        doodleAlpha: doodleAlpha ?? this.doodleAlpha,
        // التلاتة دول كانوا ناقصين من copyWith: أي نسخة معدّلة من باليت
        // كانت بترجّع لون النص على الفقاعة والخلفيات لـnull، فينزل النص
        // أبيض على فقاعة كريمي أو العكس.
        bubbleOutText: bubbleOutText ?? this.bubbleOutText,
        bar: bar ?? this.bar,
        field: field ?? this.field,
        header: header ?? this.header,
        sendButton: sendButton ?? this.sendButton,
        sendButtonIcon: sendButtonIcon ?? this.sendButtonIcon,
        extra: extra ?? this.extra,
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
      metaOut: Color.lerp(
          metaOut ?? textSecondary, other.metaOut ?? other.textSecondary, t),
      metaIn:
          Color.lerp(metaIn ?? textMuted, other.metaIn ?? other.textMuted, t),
      dateChip:
          Color.lerp(dateChip ?? elevated, other.dateChip ?? other.elevated, t),
      dateChipText: Color.lerp(dateChipText ?? textSecondary,
          other.dateChipText ?? other.textSecondary, t),
      badge: Color.lerp(badge ?? accent, other.badge ?? other.accent, t),
      link: Color.lerp(link ?? tickRead, other.link ?? other.tickRead, t),
      wallpaper: Color.lerp(wallpaper ?? bg, other.wallpaper ?? other.bg, t),
      doodleTint: Color.lerp(doodleTint ?? const Color(0x00FFFFFF),
          other.doodleTint ?? const Color(0x00FFFFFF), t),
      bubbleOutText: Color.lerp(bubbleOutText, other.bubbleOutText, t),
      bar: Color.lerp(bar, other.bar, t),
      field: Color.lerp(field, other.field, t),
      header: Color.lerp(header, other.header, t),
      sendButton: Color.lerp(sendButton, other.sendButton, t),
      sendButtonIcon: Color.lerp(sendButtonIcon, other.sendButtonIcon, t),
      extra: Color.lerp(extra ?? elevated, other.extra ?? other.elevated, t),
    );
  }
}

extension AppPaletteX on BuildContext {
  /// الباليت الحالية. الفallback لـwaDark مش عشان نختار شكل بالغلط،
  /// عشان أي اختبار ويدجت بيبني ويدجت لوحده ما يقعش.
  AppPalette get p =>
      Theme.of(this).extension<AppPalette>() ?? AppPalette.waDark;
}
