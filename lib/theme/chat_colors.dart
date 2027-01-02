import 'package:flutter/material.dart';

import 'app_theme.dart';

/// ألوان ومقاسات شاشة المحادثة في مكان واحد.
///
/// شاشة الشات مش بتقرأ لون من `Color(0x...)` مباشرة: كل لون بييجي من هنا،
/// وبيتسجّل في `ThemeData.extensions` جوه `AppTheme`، فالوضعين (نهاري/ليلي)
/// بيتغيروا مع الثيم من غير شرط في أي ويدجت.
///
/// المصدر: مواصفة التصميم النهائية (الباليت الزمردي الداكن)، وفيها كمان
/// نسختين "كلاسيك" بنفس تخطيط الشاشة بالباليت الفاتح اللي كان معتمد قبلها،
/// عشان المقارنة بينهم تبقى بنفس الكود بالظبط.
@immutable
class AppChatColors extends ThemeExtension<AppChatColors> {
  const AppChatColors({
    required this.chatBackground,
    required this.incomingBubble,
    required this.outgoingBubble,
    required this.incomingText,
    required this.outgoingText,
    required this.secondaryText,
    required this.incomingTime,
    required this.outgoingTime,
    required this.statusSent,
    required this.statusDelivered,
    required this.statusRead,
    required this.dateChipBg,
    required this.dateChipText,
    required this.quoteInBg,
    required this.quoteInBar,
    required this.quoteInSender,
    required this.quoteInBody,
    required this.quoteOutBg,
    required this.quoteOutBar,
    required this.quoteOutSender,
    required this.quoteOutBody,
    required this.reactionBg,
    required this.reactionBorder,
    required this.reactionText,
    required this.reactionSelectedBg,
    required this.reactionSelectedBorder,
    required this.reactionSelectedText,
    required this.topBarBg,
    required this.inputBarBg,
    required this.barDivider,
    required this.inputFieldBg,
    required this.inputFieldBorder,
    required this.inputIcon,
    required this.sendBtnBg,
    required this.sendBtnIcon,
    required this.topBarIcon,
    required this.online,
    required this.bubbleShadow,
    required this.groupSenderColors,
  });

  /// خلفية المحادثة نفسها (تحت الفقاعات).
  final Color chatBackground;

  final Color incomingBubble;
  final Color outgoingBubble;

  final Color incomingText;
  final Color outgoingText;

  /// النص الثانوي: تلميح حقل الكتابة، واسم المرسل في الجروب.
  final Color secondaryText;

  final Color incomingTime;
  final Color outgoingTime;

  /// ✓ واحدة: اتبعتت للسيرفر.
  final Color statusSent;

  /// ✓✓: وصلت.
  final Color statusDelivered;

  /// ✓✓: اتقرت.
  final Color statusRead;

  final Color dateChipBg;
  final Color dateChipText;

  final Color quoteInBg;
  final Color quoteInBar;
  final Color quoteInSender;
  final Color quoteInBody;

  final Color quoteOutBg;
  final Color quoteOutBar;
  final Color quoteOutSender;
  final Color quoteOutBody;

  final Color reactionBg;
  final Color reactionBorder;
  final Color reactionText;
  final Color reactionSelectedBg;
  final Color reactionSelectedBorder;
  final Color reactionSelectedText;

  final Color topBarBg;
  final Color inputBarBg;
  final Color barDivider;
  final Color inputFieldBg;
  final Color inputFieldBorder;
  final Color inputIcon;
  final Color sendBtnBg;
  final Color sendBtnIcon;
  final Color topBarIcon;

  /// نقطة «متصل» وحالة «متصل الآن».
  final Color online;

  /// ظل الفقاعة. في الوضع الليلي فاضي: الفصل بيحصل بالتباين اللوني بس.
  final List<BoxShadow> bubbleShadow;

  /// ألوان أسماء المرسلين في الجروبات (بتتوزّع بالترتيب على المرسلين).
  final List<Color> groupSenderColors;

  /// باليت المواصفة الزمردية (نسخة بديلة محفوظة للمراجعة).
  static const AppChatColors lightMineral = AppChatColors(
    chatBackground: Color(0xFFC0BDB6),
    incomingBubble: Color(0xFFFFFFFF),
    outgoingBubble: Color(0xFF0F6B50),
    incomingText: Color(0xFF121A17),
    outgoingText: Color(0xFFFFFFFF),
    secondaryText: Color(0xFF47544F),
    incomingTime: Color(0xFF54635D),
    outgoingTime: Color(0xFFD9EFE7),
    statusSent: Color(0xFFCBE5DC),
    statusDelivered: Color(0xFFD9EFE7),
    statusRead: Color(0xFF93EBFF),
    dateChipBg: Color(0xFFFFFFFF),
    dateChipText: Color(0xFF47544F),
    quoteInBg: Color(0xFFEDF2EF),
    quoteInBar: Color(0xFF0F6B50),
    quoteInSender: Color(0xFF0B5B43),
    quoteInBody: Color(0xFF47544F),
    quoteOutBg: Color(0xFF0A503B),
    quoteOutBar: Color(0xFF7CEAC2),
    quoteOutSender: Color(0xFFA6F4D6),
    quoteOutBody: Color(0xFFE3F3EC),
    reactionBg: Color(0xFFFFFFFF),
    reactionBorder: Color(0xFFC6CDC9),
    reactionText: Color(0xFF121A17),
    reactionSelectedBg: Color(0xFFD7F0E5),
    reactionSelectedBorder: Color(0xFF0F6B50),
    reactionSelectedText: Color(0xFF0B5B43),
    topBarBg: Color(0xFFFFFFFF),
    inputBarBg: Color(0xFFFFFFFF),
    barDivider: Color(0xFFD5DAD7),
    inputFieldBg: Color(0xFFEDF2EF),
    inputFieldBorder: Color(0xFFCFD6D2),
    inputIcon: Color(0xFF0F6B50),
    sendBtnBg: Color(0xFF0F6B50),
    sendBtnIcon: Color(0xFFFFFFFF),
    topBarIcon: Color(0xFF1F2A26),
    online: Color(0xFF00A884),
    bubbleShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x14000000),
        offset: Offset(0, 1),
        blurRadius: 1.5,
      ),
    ],
    groupSenderColors: <Color>[
      Color(0xFF0B5B43),
      Color(0xFF1D4E9E),
      Color(0xFF8A2861),
      Color(0xFF9A4A0B),
    ],
  );

  /// الباليت بتتولّد من نظام الألوان الواحد ([AppColors]) — مفيش لوحة تانية
  /// هنا، فتغيير البريست أو الوضع بيغيّر الفقاعات والهيدر وحقل الكتابة معاهم.
  factory AppChatColors.from(AppColors c, {required Brightness brightness}) {
    final isDark = brightness == Brightness.dark;
    // أسلوب «الشات الزمردي» في الوضع الفاتح: خلفية #EFF3F1، الوارد أبيض،
    // الصادر #007F5F، حبر #1A2422، ورمادي هادي #566561. مفيش حدود خالص —
    // الفصل بين الأسطح بالصبغة مش بالخطوط. الوضع الغامق لسه على الباليت
    // القديمة لحد ما يتعمل بالطريقة نفسها.
    const Color emerald = Color(0xFF007F5F);
    const Color canvasTint = Color(0xFFF4F4F4);
    const Color dateTint = Color(0xFFE3EDE5);
    const Color ink = Color(0xFF0E1112);
    const Color muted = Color(0xFF566561);
    // الوضع الغامق: نفس منطق الأسلوب (سطحين بلا حدود + أكسنت واحد)، بس
    // على درجات داكنة من نفس العائلة.
    const Color darkCanvas = Color(0xFF0E1513);
    const Color darkSurface = Color(0xFF16211D);
    const Color darkQuote = Color(0xFF1B2A26);
    // اقتباس **جوه الفقاعة الواردة** لازم يكون أفتح من الفقاعة نفسها.
    //
    // قبل كده كان نفس `darkQuote` في الوارد والصادر. جوه الصادر (#005C4B)
    // كان تباينه 1.87:1 — مقبول. جوه الوارد (#202C33) كان **1.05:1** —
    // يعني بلوك الاقتباس مش باين كسطح خالص، والفصل كله شايله الشريط
    // الراسي. #374B56 بيطلّع 1.57:1 على الوارد (وسايبين الصادر زي ما هو).
    //
    // مفيش قيمة موثّقة لواتساب لبلوك الاقتباس في الداكن (design-tokens.md
    // §9)، فده اختيارنا: أعلى تباين من غير ما البلوك يبان فاتح أوي.
    const Color darkQuoteIn = Color(0xFF374B56);
    const Color darkInk = Color(0xFFE9EFEC);
    const Color darkMuted = Color(0xFF9BAAA5);
    const Color darkEmeraldBar = Color(0xFF4FD1A5);
    const Color darkEmeraldName = Color(0xFF7FE3BF);
    return AppChatColors(
      chatBackground: c.chatCanvas,
      incomingBubble: c.bubbleIncomingBg,
      outgoingBubble: c.bubbleOutgoingBg,
      incomingText: c.bubbleIncomingText,
      outgoingText: c.bubbleOutgoingText,
      secondaryText: isDark ? darkMuted : muted,
      incomingTime: c.bubbleIncomingMeta,
      outgoingTime: c.bubbleOutgoingMeta,
      // على الزمردي: تدرّج في السطوع بدل تغيير العائلة اللونية.
      // التكات من توكنز AppColors، مش أبيض شفاف: الأبيض ٨٠٪ على
      // الفقاعة الفاتحة كان تباينه ١.١٢:١ (مش باين خالص).
      statusSent: c.tickSent,
      statusDelivered: c.tickDelivered,
      statusRead: c.tickRead,
      dateChipBg: isDark ? darkQuote : dateTint,
      dateChipText: isDark ? darkInk : ink,
      // بلوك الاقتباس: صبغة فاتحة جوه الفقاعة، شريط زمردي على حرف البداية.
      quoteInBg: isDark ? darkQuoteIn : const Color(0xFFEFF3F1),
      quoteInBar: isDark ? darkEmeraldBar : emerald,
      quoteInSender: isDark ? darkEmeraldName : const Color(0xFF3F8F73),
      quoteInBody: isDark ? darkMuted : const Color(0xFF404648),
      quoteOutBg: isDark ? darkQuote : canvasTint,
      quoteOutBar: isDark ? darkEmeraldBar : emerald,
      quoteOutSender: isDark ? darkEmeraldName : const Color(0xFF3F8F73),
      quoteOutBody: isDark ? darkMuted : const Color(0xFF404648),
      reactionBg: c.card,
      reactionBorder: c.border,
      reactionText: c.textPrimary,
      // الشارة المختارة: خلفية معتمة بلون primary ونص onPrimary.
      //
      // قبل كده كانت primary بشفافية 0.16 والنص primary: فوق chatCanvas في
      // الفاتح التباين كان 4.15:1 وفوق الفقاعة الصادرة في الغامق 3.21:1 —
      // الاتنين تحت 4.5. الخلفية المعتمة بتضمن التباين مهما كانت الخلفية
      // اللي تحت الشارة (كانفس، فقاعة واردة، فقاعة صادرة، كارت).
      reactionSelectedBg: c.primary,
      reactionSelectedBorder: c.primary,
      reactionSelectedText: c.onPrimary,
      topBarBg: isDark ? darkCanvas : const Color(0xFFFFFFFF),
      inputBarBg: isDark ? darkCanvas : canvasTint,
      // فاصل تحت البار: لازم يبان (3:1) بدل ما يكون شفاف تمامًا.
      barDivider: const Color(0xFF8A9691),
      inputFieldBg: isDark ? darkSurface : const Color(0xFFFFFFFF),
      // حد الحقل باين بدرجة كافية (3:1 مع خلفية الحقل) بدل حد شفاف: الحقل
      // الأبيض على الشريط الأبيض كان من غير أي إشارة بصرية للحدود.
      inputFieldBorder: const Color(0xFF7E8C88),
      inputIcon: isDark ? darkMuted : muted,
      sendBtnBg: c.primary,
      sendBtnIcon: const Color(0xFFFFFFFF),
      topBarIcon: isDark ? darkInk : ink,
      // اللون الوحيد المميز (الأكسنت) في التلات مواضع المسموحة؛ سطر
      // الحالة رمادي هادي مش أخضر.
      // نقطة الاتصال خضرا زي المرجع، وسطر الحالة نفسه رمادي.
      // أخضر نقطة الاتصال: أغمق شوية من قبل عشان يعدّي 3:1 على الكانفس
      // الفاتح (#F4F4F4) — #1FA855 كان 2.81:1.
      online: isDark ? c.success : const Color(0xFF178A46),
      bubbleShadow: isDark
          ? const <BoxShadow>[]
          : <BoxShadow>[
              BoxShadow(
                color: c.shadowColor.withValues(alpha: Opacities.a08),
                blurRadius: 2,
                offset: const Offset(0, 1),
              ),
            ],
      groupSenderColors: <Color>[
        c.primary,
        c.tickRead,
        c.warning,
        c.danger,
        c.storyRingCloseFriends,
      ],
    );
  }

  /// الباليت الافتراضية (بريست emerald) للوضعين.
  static AppChatColors get light =>
      AppChatColors.from(AppTheme.emeraldLight, brightness: Brightness.light);
  static AppChatColors get dark =>
      AppChatColors.from(AppTheme.emeraldDark, brightness: Brightness.dark);

  static AppChatColors of(BuildContext context) {
    final theme = Theme.of(context);
    final registered = theme.extension<AppChatColors>();
    if (registered != null) return registered;
    return theme.brightness == Brightness.dark ? dark : light;
  }

  @override
  AppChatColors copyWith({
    Color? chatBackground,
    Color? incomingBubble,
    Color? outgoingBubble,
    Color? incomingText,
    Color? outgoingText,
    Color? secondaryText,
    Color? incomingTime,
    Color? outgoingTime,
    Color? statusSent,
    Color? statusDelivered,
    Color? statusRead,
    Color? dateChipBg,
    Color? dateChipText,
    Color? quoteInBg,
    Color? quoteInBar,
    Color? quoteInSender,
    Color? quoteInBody,
    Color? quoteOutBg,
    Color? quoteOutBar,
    Color? quoteOutSender,
    Color? quoteOutBody,
    Color? reactionBg,
    Color? reactionBorder,
    Color? reactionText,
    Color? reactionSelectedBg,
    Color? reactionSelectedBorder,
    Color? reactionSelectedText,
    Color? topBarBg,
    Color? inputBarBg,
    Color? barDivider,
    Color? inputFieldBg,
    Color? inputFieldBorder,
    Color? inputIcon,
    Color? sendBtnBg,
    Color? sendBtnIcon,
    Color? topBarIcon,
    Color? online,
    List<BoxShadow>? bubbleShadow,
    List<Color>? groupSenderColors,
  }) {
    return AppChatColors(
      chatBackground: chatBackground ?? this.chatBackground,
      incomingBubble: incomingBubble ?? this.incomingBubble,
      outgoingBubble: outgoingBubble ?? this.outgoingBubble,
      incomingText: incomingText ?? this.incomingText,
      outgoingText: outgoingText ?? this.outgoingText,
      secondaryText: secondaryText ?? this.secondaryText,
      incomingTime: incomingTime ?? this.incomingTime,
      outgoingTime: outgoingTime ?? this.outgoingTime,
      statusSent: statusSent ?? this.statusSent,
      statusDelivered: statusDelivered ?? this.statusDelivered,
      statusRead: statusRead ?? this.statusRead,
      dateChipBg: dateChipBg ?? this.dateChipBg,
      dateChipText: dateChipText ?? this.dateChipText,
      quoteInBg: quoteInBg ?? this.quoteInBg,
      quoteInBar: quoteInBar ?? this.quoteInBar,
      quoteInSender: quoteInSender ?? this.quoteInSender,
      quoteInBody: quoteInBody ?? this.quoteInBody,
      quoteOutBg: quoteOutBg ?? this.quoteOutBg,
      quoteOutBar: quoteOutBar ?? this.quoteOutBar,
      quoteOutSender: quoteOutSender ?? this.quoteOutSender,
      quoteOutBody: quoteOutBody ?? this.quoteOutBody,
      reactionBg: reactionBg ?? this.reactionBg,
      reactionBorder: reactionBorder ?? this.reactionBorder,
      reactionText: reactionText ?? this.reactionText,
      reactionSelectedBg: reactionSelectedBg ?? this.reactionSelectedBg,
      reactionSelectedBorder: reactionSelectedBorder ?? this.reactionSelectedBorder,
      reactionSelectedText: reactionSelectedText ?? this.reactionSelectedText,
      topBarBg: topBarBg ?? this.topBarBg,
      inputBarBg: inputBarBg ?? this.inputBarBg,
      barDivider: barDivider ?? this.barDivider,
      inputFieldBg: inputFieldBg ?? this.inputFieldBg,
      inputFieldBorder: inputFieldBorder ?? this.inputFieldBorder,
      inputIcon: inputIcon ?? this.inputIcon,
      sendBtnBg: sendBtnBg ?? this.sendBtnBg,
      sendBtnIcon: sendBtnIcon ?? this.sendBtnIcon,
      topBarIcon: topBarIcon ?? this.topBarIcon,
      online: online ?? this.online,
      bubbleShadow: bubbleShadow ?? this.bubbleShadow,
      groupSenderColors: groupSenderColors ?? this.groupSenderColors,
    );
  }

  @override
  AppChatColors lerp(covariant AppChatColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t) ?? a;
    return AppChatColors(
      chatBackground: mix(chatBackground, other.chatBackground),
      incomingBubble: mix(incomingBubble, other.incomingBubble),
      outgoingBubble: mix(outgoingBubble, other.outgoingBubble),
      incomingText: mix(incomingText, other.incomingText),
      outgoingText: mix(outgoingText, other.outgoingText),
      secondaryText: mix(secondaryText, other.secondaryText),
      incomingTime: mix(incomingTime, other.incomingTime),
      outgoingTime: mix(outgoingTime, other.outgoingTime),
      statusSent: mix(statusSent, other.statusSent),
      statusDelivered: mix(statusDelivered, other.statusDelivered),
      statusRead: mix(statusRead, other.statusRead),
      dateChipBg: mix(dateChipBg, other.dateChipBg),
      dateChipText: mix(dateChipText, other.dateChipText),
      quoteInBg: mix(quoteInBg, other.quoteInBg),
      quoteInBar: mix(quoteInBar, other.quoteInBar),
      quoteInSender: mix(quoteInSender, other.quoteInSender),
      quoteInBody: mix(quoteInBody, other.quoteInBody),
      quoteOutBg: mix(quoteOutBg, other.quoteOutBg),
      quoteOutBar: mix(quoteOutBar, other.quoteOutBar),
      quoteOutSender: mix(quoteOutSender, other.quoteOutSender),
      quoteOutBody: mix(quoteOutBody, other.quoteOutBody),
      reactionBg: mix(reactionBg, other.reactionBg),
      reactionBorder: mix(reactionBorder, other.reactionBorder),
      reactionText: mix(reactionText, other.reactionText),
      reactionSelectedBg: mix(reactionSelectedBg, other.reactionSelectedBg),
      reactionSelectedBorder:
          mix(reactionSelectedBorder, other.reactionSelectedBorder),
      reactionSelectedText:
          mix(reactionSelectedText, other.reactionSelectedText),
      topBarBg: mix(topBarBg, other.topBarBg),
      inputBarBg: mix(inputBarBg, other.inputBarBg),
      barDivider: mix(barDivider, other.barDivider),
      inputFieldBg: mix(inputFieldBg, other.inputFieldBg),
      inputFieldBorder: mix(inputFieldBorder, other.inputFieldBorder),
      inputIcon: mix(inputIcon, other.inputIcon),
      sendBtnBg: mix(sendBtnBg, other.sendBtnBg),
      sendBtnIcon: mix(sendBtnIcon, other.sendBtnIcon),
      topBarIcon: mix(topBarIcon, other.topBarIcon),
      online: mix(online, other.online),
      bubbleShadow: t < 0.5 ? bubbleShadow : other.bubbleShadow,
      groupSenderColors:
          t < 0.5 ? groupSenderColors : other.groupSenderColors,
    );
  }
}

/// مقاسات الخط في شاشة المحادثة.
abstract final class ChatTypography {
  /// نص الرسالة.
  ///
  /// الخط العربي المشحون (Cairo) بيحتاج ارتفاع سطر أوسع من الخط اللاتيني:
  /// 1.3 كان بيخلّي سطرين ورا بعض يلزقوا في الفقاعة.
  static const double messageSize = 16;

  /// ارتفاع السطر.
  ///
  /// ارتفاع سطر نص الرسالة — **1.73** (الرقم الوحيد المقاس).
  ///
  /// المرجع: القياس على لقطة المستخدم بمعامل الكثافة الصح (dp = px / 3،
  /// شاشته 1080px على 3x = 360dp): المسافة بين سطرين 83px = 27.7dp،
  /// و27.7 / 16 = **1.73**. العربي في أندرويد بيتمدّد طبيعي لـ26.5–28dp
  /// عند 16sp، فـ1.65 كان تقديرًا جوه النطاق؛ القياس هو اللي بيغلب.
  ///
  /// **الفراغ الزايد:** Flutter بيوزّع الزيادة فوق أول سطر وتحت آخر سطر،
  /// وده اللي كان بيخلّي الفقاعة تبان أوسع من اللازم. الحل في
  /// `ChatTextBubble`: `StrutStyle(forceStrutHeight: true)` +
  /// `TextHeightBehavior(applyHeightToFirstAscent/LastDescent: false)`.
  ///
  /// كانت 1.374 — أقل من القياس بـ٢٠٪، فالسطور العربي (خصوصًا بالتشكيل)
  /// كانت مزنوقة في الفقاعة.
  static const double? messageHeight = 1.73;

  /// وزن نص الرسالة: المرجع أتقل من 400 العادي.
  static const FontWeight messageWeight = FontWeight.w500;

  /// الوقت جوه الفقاعة — أرقام بعرض متساوٍ عشان الفقاعة ماتتغيرش بين
  /// 10:11 و10:48.
  /// مقاس من سكرين شوت المستخدم: ارتفاع سطر الوقت ٣٣px على كثافة ٣x
  /// = ١١dp شاملة الصاعد والنازل. كان 11.5.
  static const double timeSize = 11;

  /// نزول الوقت تحت خط أساس آخر سطر في الفقاعة.
  /// مقاس من لقطة المستخدم: 2dp. التنفيذ سالب جوه الـStack، فالفقاعة
  /// مش بتطول بسببه (الحشوة السفلية 5dp بتستوعبه).
  static const double timeBaselineOffset = 2;
  static const FontFeature tabular = FontFeature.tabularFigures();

  /// شيب التاريخ.
  static const double dateSize = 12.5;

  /// اسم المرسل في الجروب.
  static const double senderSize = 13;

  /// نص أزرار الكارت التجاري (ك-٤): ١٣٫٣٣px / وزن ٤٠٠.
  static const double businessButtonSize = 13.33;

  /// اسم ونص الاقتباس.
  static const double quoteSenderSize = 13;
  static const double quoteBodySize = 13;

  /// الهيدر.
  static const double titleSize = 16;
  static const double statusSize = 12;
}
