import 'package:flutter/material.dart';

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

  /// باليت المواصفة الزمردية — ليلي (نسخة بديلة).
  static const AppChatColors darkMineral = AppChatColors(
    chatBackground: Color(0xFF0B1114),
    incomingBubble: Color(0xFF3A464D),
    outgoingBubble: Color(0xFF115A44),
    incomingText: Color(0xFFF2F6F4),
    outgoingText: Color(0xFFF2F6F4),
    secondaryText: Color(0xFFC2CEC9),
    incomingTime: Color(0xFFC2CEC9),
    outgoingTime: Color(0xFFC8E2D8),
    statusSent: Color(0xFFB4D3C7),
    statusDelivered: Color(0xFFC8E2D8),
    statusRead: Color(0xFF93EBFF),
    dateChipBg: Color(0xFF3A464D),
    dateChipText: Color(0xFFE1EAE7),
    quoteInBg: Color(0xFF2A343A),
    quoteInBar: Color(0xFF5EE6B8),
    quoteInSender: Color(0xFF6EE8BE),
    quoteInBody: Color(0xFFC2CEC9),
    quoteOutBg: Color(0xFF0B3E2F),
    quoteOutBar: Color(0xFF7CEAC2),
    quoteOutSender: Color(0xFFA6F4D6),
    quoteOutBody: Color(0xFFC8E2D8),
    reactionBg: Color(0xFF232C31),
    reactionBorder: Color(0xFF4B5B63),
    reactionText: Color(0xFFF2F6F4),
    reactionSelectedBg: Color(0xFF165E48),
    reactionSelectedBorder: Color(0xFF6EE8BE),
    reactionSelectedText: Color(0xFFF2F6F4),
    topBarBg: Color(0xFF141D22),
    inputBarBg: Color(0xFF141D22),
    barDivider: Color(0xFF263239),
    inputFieldBg: Color(0xFF212B31),
    inputFieldBorder: Color(0xFF3A474F),
    inputIcon: Color(0xFF6EE8BE),
    sendBtnBg: Color(0xFF177A5C),
    sendBtnIcon: Color(0xFFFFFFFF),
    topBarIcon: Color(0xFFD4DFDC),
    online: Color(0xFF00A884),
    bubbleShadow: <BoxShadow>[],
    groupSenderColors: <Color>[
      Color(0xFF6EE8BE),
      Color(0xFF8AC6FF),
      Color(0xFFFFA3CC),
      Color(0xFFFFD07A),
    ],
  );

  /// الباليت المعتمدة نهائيًا من المستخدم — نهاري.
  static const AppChatColors light = AppChatColors(
    chatBackground: Color(0xFFEFEAE2),
    incomingBubble: Color(0xFFFFFFFF),
    outgoingBubble: Color(0xFFD9FDD3),
    incomingText: Color(0xFF111B21),
    outgoingText: Color(0xFF111B21),
    secondaryText: Color(0xFF667781),
    incomingTime: Color(0xFF667781),
    // وقت الصادر على الأخضر الفاتح محتاج أغمق من وقت الوارد عشان يبان.
    outgoingTime: Color(0xFF3E5B4C),
    statusSent: Color(0xFF6B8577),
    statusDelivered: Color(0xFF5B7A6B),
    statusRead: Color(0xFF53BDEB),
    dateChipBg: Color(0xFFFFFFFF),
    dateChipText: Color(0xFF667781),
    quoteInBg: Color(0xFFF0F2F5),
    quoteInBar: Color(0xFF008069),
    quoteInSender: Color(0xFF008069),
    quoteInBody: Color(0xFF667781),
    quoteOutBg: Color(0xFFF0F2F5),
    quoteOutBar: Color(0xFF008069),
    quoteOutSender: Color(0xFF008069),
    quoteOutBody: Color(0xFF4E5C55),
    reactionBg: Color(0xFFFFFFFF),
    reactionBorder: Color(0xFFE5E7EB),
    reactionText: Color(0xFF111B21),
    reactionSelectedBg: Color(0xFFD9FDD3),
    reactionSelectedBorder: Color(0xFF00A884),
    reactionSelectedText: Color(0xFF111B21),
    topBarBg: Color(0xFFFFFFFF),
    inputBarBg: Color(0xFFF0F2F5),
    barDivider: Color(0xFFE5E7EB),
    inputFieldBg: Color(0xFFFFFFFF),
    inputFieldBorder: Color(0xFFE5E7EB),
    inputIcon: Color(0xFF00A884),
    sendBtnBg: Color(0xFF00A884),
    sendBtnIcon: Color(0xFFFFFFFF),
    topBarIcon: Color(0xFF111B21),
    online: Color(0xFF00A884),
    bubbleShadow: <BoxShadow>[
      BoxShadow(
        color: Color(0x14000000),
        offset: Offset(0, 1),
        blurRadius: 1.5,
      ),
    ],
    groupSenderColors: <Color>[
      Color(0xFF008069),
      Color(0xFF1D4E9E),
      Color(0xFF8A2861),
      Color(0xFF9A4A0B),
    ],
  );

  /// الباليت المعتمدة نهائيًا من المستخدم — ليلي (نفس الموك-أب).
  static const AppChatColors dark = AppChatColors(
    chatBackground: Color(0xFF0B141A),
    incomingBubble: Color(0xFF202C33),
    outgoingBubble: Color(0xFF005C4B),
    incomingText: Color(0xFFE9EDEF),
    outgoingText: Color(0xFFE9EDEF),
    secondaryText: Color(0xFF8696A0),
    incomingTime: Color(0xFF8696A0),
    // على الأخضر الغامق، وقت الصادر لازم يبقى فاتح مش رمادي غامق.
    outgoingTime: Color(0xFFC9E7DA),
    statusSent: Color(0xFF9FC4B5),
    statusDelivered: Color(0xFFB5D6C8),
    statusRead: Color(0xFF53BDEB),
    dateChipBg: Color(0xFF182229),
    dateChipText: Color(0xFF8696A0),
    quoteInBg: Color(0xFF182229),
    quoteInBar: Color(0xFF00A884),
    quoteInSender: Color(0xFF00A884),
    quoteInBody: Color(0xFF8696A0),
    quoteOutBg: Color(0xFF025144),
    quoteOutBar: Color(0xFF00A884),
    quoteOutSender: Color(0xFF00A884),
    quoteOutBody: Color(0xFFD1D7DB),
    reactionBg: Color(0xFF182229),
    reactionBorder: Color(0xFF222E35),
    reactionText: Color(0xFFE9EDEF),
    reactionSelectedBg: Color(0xFF005C4B),
    reactionSelectedBorder: Color(0xFF00A884),
    reactionSelectedText: Color(0xFFE9EDEF),
    topBarBg: Color(0xFF111B21),
    inputBarBg: Color(0xFF111B21),
    barDivider: Color(0xFF222E35),
    inputFieldBg: Color(0xFF2A3942),
    inputFieldBorder: Color(0xFF2A3942),
    inputIcon: Color(0xFF8696A0),
    sendBtnBg: Color(0xFF00A884),
    sendBtnIcon: Color(0xFFFFFFFF),
    topBarIcon: Color(0xFFAEBAC1),
    online: Color(0xFF00A884),
    bubbleShadow: <BoxShadow>[],
    groupSenderColors: <Color>[
      Color(0xFF00A884),
      Color(0xFF8AC6FF),
      Color(0xFFFFA3CC),
      Color(0xFFFFD07A),
    ],
  );

  /// الباليت المسجّلة في الثيم الحالي. لو الشاشة اتفتحت في اختبار أو في
  /// سياق من غير الثيم بتاعنا، بنرجع للباليت حسب وضع الإضاءة.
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
  static const double messageSize = 16;
  static const double messageHeight = 1.3;

  /// الوقت جوه الفقاعة — أرقام بعرض متساوٍ عشان الفقاعة ماتتغيرش بين
  /// 10:11 و10:48.
  static const double timeSize = 11.5;
  static const FontFeature tabular = FontFeature.tabularFigures();

  /// شيب التاريخ.
  static const double dateSize = 12;

  /// اسم المرسل في الجروب.
  static const double senderSize = 13;

  /// اسم ونص الاقتباس.
  static const double quoteSenderSize = 13;
  static const double quoteBodySize = 13;

  /// الهيدر.
  static const double titleSize = 17;
  static const double statusSize = 12;
}
