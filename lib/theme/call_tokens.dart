import 'package:flutter/material.dart';

/// توكنز «المشهد الغامق»: شاشة المكالمة وسجلها، وحدود كارت الحالة.
///
/// ليه ملف مستقل ومش في الباليت؟ لأن الخلفية دي غامقة في الوضعين (زي
/// `callCanvas`)، فالقيم مش بتتبع الباليت: الذهبي على خلفية غامقة لازم يفضل
/// الذهبي نفسه في الفاتح والداكن. وكلها في `lib/theme` عشان تفضل توكنز
/// حقيقية، ومفيش رقم أو لون سايب في أي شاشة.
abstract final class CallTokens {
  const CallTokens._();

  /// الذهبي: اسم المتصل، أيقونات الأزرار العادية، وحدود الحلقتين.
  static const Color callGold = Color(0xFFD4AF37);
  static const Color callGoldBorder = Color(0xFF9E8230);

  /// أيقونة الزرار المفعّل (كتم/سماعة) فوق الذهبي.
  static const Color callOnGold = Color(0xFF0B141A);

  static const Color callTextPrimary = Color(0xFFEDF3F1);
  static const Color callTextSecondary = Color(0xFFB2C2BE);

  /// نص حالة المكالمة تحت الاسم («جارية» / «بيتوصل…» / «انتهت المكالمة»).
  ///
  /// أفتح من [callTextSecondary] عن قصد: النص ده 14px على خلفية غامقة،
  /// والتباين المقاس على callCanvas (#071210) بقى **13.9:1** بدل 10.3:1.
  static const Color callStatusText = Color(0xFFD3DFDB);
  static const Color callTextDisabled = Color(0xFF849994);

  /// أخضر زرار المكالمة الصوتية في هيدر المحادثة.
  ///
  /// مقاس من لقطة المستخدم 341612 (1080×255): الوضع (7,210,102) على ٣٢
  /// بكسل متطابقة. ده أخضر مختلف عن أخضر المايك (#21C063): واتساب
  /// بيستخدم أخضر أفتح لزرار المكالمة، والأيقونة اللي جنبه (فيديو) أبيض.
  static const Color callActionGreen = Color(0xFF07D266);

  /// لون أيقونة الشخص في الأفاتار الافتراضي (مفيش صورة).
  static const Color callPersonIcon = Color(0xFF25D3B0);

  /// خلفية الزرار العادي، وخلفية زرار الإنهاء.
  static const Color callButtonFill = Color(0xFF10201D);
  static const Color callEndFill = Color(0xFFB42318);
  static const Color callOnEnd = Color(0xFFFFFFFF);

  /// حلقتا الأفاتار: الخارجية والداخلية بسمك [callRingStroke].
  static const double callRingOuter = 192;
  static const double callRingInner = 156;
  static const double callRingStroke = 1;

  /// شارة جودة الاتصال.
  static const double callPillHeight = 30;
  static const double callPillPadH = 14;
  static const double callPillPadV = 6;
  static const double callPillDot = 8;
  static const double callPillTopGap = 24;

  /// المسافات العمودية في كتلة بيانات المتصل.
  static const double callInfoTopGap = 16;
  static const double callStatusGap = 6;
  static const double callTimerGap = 4;

  /// صف الأزرار والتذييل.
  ///
  /// من `layout/0x7f0e033a.xml`: كل زرار تحكم عنده `layout_marginTop/Bottom`
  /// = `0x7f0701d3` = **8dp** و`Start/End` = `0x7f0701d2` = **0dp**، ومجموعة
  /// الأزرار `button_group_stub` عندها `Start/End` = `0x7f0701d8` = **8dp**.
  static const double callButtonsBottomGap = 8;
  static const double callButtonsPadH = 8;

  /// هوامش الهيدر: `header_text` فوق/تحت `0x7f0701e4`/`0x7f0701dc` = **16dp**،
  /// والفاصل `divider` = `0x7f071365` = **0.5dp** (`0x7f0e033a`/`0x7f0e0341`).
  static const double callHeaderPadV = 16;
  static const double callRowMarginTop = 8;
  static const double callHeaderDivider = 0.5;

  /// شاشة المكالمة الواردة (`0x7f0e01b6`): حاويتين `CallResponseLayout`
  /// بعرض 0dp + weight 1 (نص الشاشة لكل واحدة) وارتفاع **180dp**،
  /// والأزرار `gravity=bottom` جواهم (`0x7f0701e5` = 58dp للمقبض المنزلق).
  static const double callIncomingRowHeight = 180;

  // ---------------- لوحة الأرقام (`layout/0x7f0e1941.xml`) ----------------
  // `keypad_display`: 30sp، سطر واحد، `lineSpacingExtra=3sp`، وزن 300،
  // `ellipsize=start`، وهوامش فوق `0x7f071410` (4dp) وتحت `0x7f071420` (8dp).
  // الشبكة: `GridLayout` 4 صفوف × 3 أعمدة، كل زرار `DialpadButton` ارتفاعه
  // **88dp** بعرض 0dp + `columnWeight=1` (أثلاث متساوية).
  static const double dialpadDisplaySize = 30;
  static const double dialpadDisplayLineSpacing = 3;
  static const double dialpadDisplayPadTop = 4;
  static const double dialpadDisplayPadBottom = 8;
  static const double dialpadKeyHeight = 88;
  static const int dialpadRows = 4;
  static const int dialpadCols = 3;

  /// لون الفاصل: مشتق من [callTextDisabled] بشفافية (لون الـAPK مش مستخرج).
  static const Color callHeaderDividerColor = Color(0x33849994);
  static const double callFooterGap = 20;
  /// أيقونة أزرار المكالمة: الـAPK بيرسم `ic_voip_mute_filled_selector` /
  /// `ic_action_end_call_filled` / `ic_call_white` على **24dp**
  /// (`icons-f59f3296.md`)، جوه `WDSButton` مقاس large.
  static const double callIconSize = 24;

  /// صف سجل المكالمات.
  // من `layout/0x7f0e03a9`: صف تاب المكالمات WDSListItem ارتفاعه الأدنى
  // `?0x7f040406` → `0x7f0703bd` = 66dp، وحاوية الأفاتار `0x7f070906` = 54dp،
  // وهوامش الصف `0x7f070907` = 8dp. أيقونة الاتجاه 24dp (`vec_ic_call_received`).
  static const double historyRowMinHeight = 66;
  static const double historyAvatar = 54;
  static const double historyIconSize = 24;

  /// نجمة «المفضلة» في صف السجل — أصغر من أيقونة الصف عمدًا (من الـAPK).
  static const double historyStarSize = 20;

  /// لوحة الأرقام: رقم المفتاح وحروفه، والمسافة اللي بتوازن مفتاح الاتصال
  /// في الصف الأخير (٣ أعمدة: فراغ + اتصال + فراغ مساوي).
  static const double dialerDigitSize = 30;
  static const double dialerLettersSize = 11;
  static const double dialerBalanceGap = 64;

  /// قطر دايرة مفتاح الاتصال الأخضر.
  static const double dialerKeyCircle = 64;

  /// أيقونة «جهات الاتصال» في شريط الدايلر.
  static const double dialerContactIcon = 20;

  /// شريط المفضلة فوق لوحة الأرقام: أفاتار 40، خانة 56، واسم 12.
  ///
  /// الأرقام من غير سند في الـAPK: شريط المفضلة في اللوحة مش موجود في
  /// واتساب، فهو تصميم عندنا. القيم متسقة مع سلم المسافات (Space.u8/u16)
  /// ومقاسات أفاتار القايمة.
  static const double dialerFavouritesHeight = 68;
  static const double dialerFavouriteWidth = 56;
  static const double dialerFavouriteAvatar = 40;
  static const double dialerFavouriteLabel = 12;
  static const double historyRowMarginH = 8;

  /// نصوص صف المكالمة: الاسم 17sp وسطر الوقت/النوع 15sp، من غير lineHeight
  /// (الـAPK بيحط `textSize` صريح ومفيش `lineHeight` في الصف).
  static const TextStyle historyTitle =
      TextStyle(fontSize: 17, fontWeight: FontWeight.w600);
  static const TextStyle historySubtitle =
      TextStyle(fontSize: 15, fontWeight: FontWeight.w400);
  static const double historyDividerThickness = 0.8;
  static const double historyDividerIndent = 80;
  /// شفافية الزرار المعطّل (دايلر: زرار الاتصال والرقم فاضي) وشفافية
  /// أيقونته. 0.35/0.6 = القيم اللي اتقاست على لقطة واتساب.
  static const double disabledFillAlpha = 0.35;
  static const double disabledIconAlpha = 0.6;

  /// شفافية أزرار شاشة المكالمة وهي معطّلة (الكتم قبل ما الصوت يشتغل).
  static const double disabledButtonAlpha = 0.45;

  /// باد الأرقام جوّه المكالمة: 30sp للمفتاح و11sp للحروف تحته
  /// (من لوحة أرقام الـAPK).
  static const double dialpadKeyTextSize = 30;
  static const double dialpadSubTextSize = 11;
}

/// حدود كارت نص الحالة: زوايا L رقيقة فوق حد ذهبي.
abstract final class StatusSceneTokens {
  const StatusSceneTokens._();

  static const double textCardMaxWidth = 560;
  static const double textCardMarginH = 20;
  static const double textCardPadding = 24;
  static const double cornerSize = 14;
  static const double cornerStroke = 1.2;
  /// الفراغ فوق شريط التقدم في العارض. صفر: الشريط ملزوق في أول
  /// المحتوى تحت شريط الحالة مباشرةً — كان ١٠dp وده اللي كان بيبان
  /// كفراغ أعلى الشريط في العارض.
  static const double progressTopGap = 0;
  static const double headerAvatar = 40;
  static const double headerRingWidth = 2;
  static const double headerHeight = 56;
  static const double replyBarMinHeight = 64;
  static const double replyFieldMinHeight = 48;
  static const double replySendSize = 48;

}
