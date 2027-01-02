import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../domain/models/message.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import 'link_text.dart';

/// فقاعة النص.
///
/// ودجت عرض بس: الوقت والتكات بيوصلوا كـ[meta] جاهز من الشات، وعرضهم
/// ([metaWidth]) وستايلهم ([metaStyle]) كذلك — عشان الفقاعة ما تحتاجش
/// تعرف حاجة عن حالة القراءة ولا عن المخزون.
///
/// الوقت مش جوه النص: النص بيتقاس بعرضه الكامل، والوقت بيتحط على حرف
/// النهاية في آخر سطر (شوف التخطيط تحت). مفيش WidgetSpan خالص.

/// نص الفقاعة كـ[TextSpan] بيختار الخط لكل مقطع بنفسه.
///
class ChatTextBubble extends StatelessWidget {
  const ChatTextBubble({
    super.key,
    required this.message,
    required this.mine,
    required this.meta,
    required this.metaStyle,
    required this.metaWidth,
    required this.expanded,
    required this.onToggleExpanded,
    this.minWidth = 0,
    this.onOpenLink,
    this.quote,
  });

  final ChatMessage message;
  final bool mine;

  /// كارت الاقتباس اللي بيقعد **جوه** الفقاعة فوق النص: رد على رسالة، أو
  /// رد على حالة.
  ///
  /// الكارت ([ChatReplyQuote]) كان موجود ومحدش بيرسمه: `_replyQuote` في
  /// الشات كانت معرّفة ومش مستخدمة، والفقاعة كانت بتاخد `minWidth` بس
  /// (مساحة الاقتباس) من غير ما تعرضه — فالرد كان بيوصل نص عريان من غير
  /// أي إشارة إنه رد على حاجة.
  final Widget? quote;

  /// وقت الرسالة وعلامة القراءة.
  final Widget meta;
  final TextStyle metaStyle;

  /// عرض الميتا المقاس في الشات.
  ///
  /// بتتنادى بالـcontext بتاع التخطيط نفسه (جوه الـLayoutBuilder) عشان
  /// القياس يبقى من نفس مكان الشجرة اللي النص بيترسم فيه بالظبط.
  final double Function(BuildContext context) metaWidth;

  /// الرسالة الطويلة مفتوحة؟
  final bool expanded;

  /// «اقرأ المزيد / اقرأ أقل».
  final VoidCallback onToggleExpanded;

  /// للاختبارات: بديل عن فتح المتصفح. في التطبيق بيبقى `launchUrl`.
  final Future<void> Function(String url)? onOpenLink;

  /// أقل عرض للفقاعة (بكسل) جاي من اللي فوق النص — صندوق الاقتباس.
  ///
  /// الفقاعة بتاخد `max(كتلة النص، العرض ده)`، والوقت بيتثبّت على العرض
  /// النهائي ده. من غير الرقم ده، فقاعة رد باقتباس أعرض من نصها كانت
  /// تخلّي الوقت يعوم في وسط الفقاعة بدل زاوية النهاية السفلية.
  final double minWidth;

  /// فراغ الوقت عن آخر كلمة لما يقعد جنبها في نفس السطر.
  static const double _metaGap = 8;

  /// فراغ الوقت لما ينزل سطر لوحده تحت النص.

  /// أطول من كده بيتقصّر مع «اقرأ المزيد».
  static const int _longChars = 700;
  static const int _longLines = 10;
  static const int _collapsedLines = 10;

  /// سطر ثابت لكل الرسالة: الطول بيتحدد من التوكن مش من أطول جلايف.
  static StrutStyle _strut(TextStyle style) => StrutStyle(
        fontSize: style.fontSize ?? ChatTypography.messageSize,
        height: style.height ?? ChatTypography.messageHeight,
        forceStrutHeight: true,
      );

  /// مفيش فراغ زايد فوق أول سطر ولا تحت آخر سطر.
  static const TextHeightBehavior _heightBehavior = TextHeightBehavior(
    applyHeightToFirstAscent: false,
    applyHeightToLastDescent: false,
  );

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    // الرسالة المحذوفة بتتعرض بنص ثابت بدل المحتوى، وبنفس مكانها في القايمة.
    final text = message.isDeleted ? kDeletedMessageText : message.content;
    // مقاسات نص الرسالة محليًا لحد ما التوكنز تتحدّث من صاحبها:
    // Naskh 16 / 1.5، وtracking صفر (أي tracking بيقطع الوصل العربي).
    final style = TextStyle(
      // خط نص الرسالة: نفس خط الوقت بالظبط. قبل كده كان النص بيورّث خط
      // الواجهة (Cairo) والوقت بس هو اللي بياخد خط الشات — فالفقاعة كانت
      // بخطين مختلفين في نفس السطر، والشكل مكنش زي واتساب.
      fontFamily: AppFonts.chatFontOverride ?? AppFonts.chatFamily, // design-lint: ok (خط نص الرسالة من التوكن)
      // البدائل: Naskh مفيهوش لاتيني، فبدونها «QA Test» بيطلع سيريف.
      fontFamilyFallback: AppFonts.chatFallback,
      // المقاس من التوكنز، مش رقم مكتوب هنا: قبل كده كان 16/1.5 مثبّت
      // في الودجت والتوكن بيقول 17/1.37، فأي حد يغيّر التوكن ما كانش
      // بيحصل حاجة.
      fontSize: ChatTypography.messageSize,
      fontWeight: ChatTypography.messageWeight,
      height: ChatTypography.messageHeight, // null = طبيعي
      letterSpacing: 0,
      leadingDistribution: TextLeadingDistribution.even,
      // المواصفة: الرسالة المحذوفة نص مائل بلون معطّل.
      fontStyle: message.isDeleted ? FontStyle.italic : null,
      color: message.isDeleted
          ? context.colors.textDisabled
          : (mine ? c.outgoingText : c.incomingText),
    );
    final long = text.length > _longChars ||
        '\n'.allMatches(text).length > _longLines;
    final int? maxLines = long && !expanded ? _collapsedLines : null;
    final TextOverflow? overflow =
        long && !expanded ? TextOverflow.ellipsis : null;
    // اتجاه النص من أول حرف قوي فيه، مش من لغة الواجهة: رسالة إنجليزي جوه
    // واجهة عربية كانت بتتحاذى يمين وعلامات الترقيم بتتقلب، ورسالة عربي
    // جوه واجهة إنجليزي كانت بتتحاذى شمال. واتساب بيحدد الاتجاه من النص.
    final TextDirection dir = _bubbleDirection(
      text,
      Directionality.of(context),
    );
    final Widget body = LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double avail = constraints.maxWidth;
        // القياس بنفس الستايل الفعّال اللي النص بيترسم بيه، ومن نفس المكان
        // في الشجرة (جوه الـScaffold): من غير كده الخط بيطلع فاضي في القياس
        // والعرض المقاس بيطلع غلط والفقاعة بتاخد أقصى عرض على الفاضي.
        final TextStyle measureStyle =
            DefaultTextStyle.of(context).style.merge(style);
        final TextScaler scaler = MediaQuery.textScalerOf(context);
        final double measuredMeta = metaWidth(context);
        // الآلية (نفس واتساب): الوقت بيقعد **دايمًا** في آخر سطر، والنص
        // بيتلفّ حوله.
        //
        // الطريقة: بناخد مساحة الوقت من عرض اللفّ نفسه. صندوق النص بيبقى
        // (عرض الفقاعة − مساحة الوقت)، والوقت بيقعد في المساحة اللي
        // فضلت في آخر سطر. يعني آخر سطر مستحيل يوصل لحرف الفقاعة، فالوقت
        // بيلاقي مكانه من غير ما ينزل سطر لوحده.
        //
        // جرّبنا قبل كده `WidgetSpan` فاضي في آخر النص عشان المحرّك يلفّ
        // حواليه، بس المحرّك بيكسر السطر **قبل** الـWidgetSpan لما ما
        // يلاقيش مكان، فالوقت بينزل سطر لوحده والكلام يفضل فوق.
        final double metaSlot = measuredMeta + _metaGap;
        double full = 0;

        _Metrics measureAt(double width) {
          final TextPainter tp = TextPainter(
            text: chatTextSpan(text, measureStyle),
            // نفس اتجاه الرسم: القياس باتجاه تاني بيطلّع عرض سطر مختلف
            // (لفّ وترتيب علامات) فالفقاعة كانت تتقاس غلط.
            textDirection: dir,
            maxLines: maxLines,
            textAlign: TextAlign.start,
            textScaler: scaler,
            // نفس السترت والسلوك اللي بيترسم بيهم، وإلا القياس بيطلع
            // أطول من الرسم والفقاعة بتاخد ارتفاع مش بتستخدمه.
            strutStyle: _strut(measureStyle),
            textHeightBehavior: _heightBehavior,
          )..layout(maxWidth: width);
          double wide = 0;
          for (final LineMetrics m in tp.computeLineMetrics()) {
            if (m.width > wide) wide = m.width;
          }
          final _Metrics out = _Metrics(wide, wide, tp.height);
          tp.dispose();
          return out;
        }

        if (avail.isFinite && avail > 0) {
          // أقصى عرض متاح للنص بعد ما نحجز مساحة الوقت.
          final double room = math.max(0.0, avail - metaSlot);
          final _Metrics m = measureAt(room);
          // الفقاعة = النص + مساحة الوقت، وبحد أدنى من اللي فوق النص
          // (صندوق الاقتباس) وبحد أقصى عرض المتاح.
          full = math.max(minWidth, math.min(avail, m.widest + metaSlot));
          if (full < 1) full = avail;
        }
        return SizedBox(
          width: full.isFinite ? full : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              // النص هو الطفل غير الموضّع، فالـStack بياخد ارتفاعه منه.
              // حشوة النهاية بتحجز مساحة الوقت من عرض اللفّ.
              Padding(
                padding: EdgeInsetsDirectional.only(end: metaSlot),
                child: _LinkText(
                  text: text,
                  onOpenLink: onOpenLink,
                  style: style,
                  linkStyle: style.copyWith(
                    color: context.p.link,
                    decoration: TextDecoration.underline,
                    decorationColor: context.p.link,
                  ),
                  maxLines: maxLines,
                  overflow: overflow,
                  // start بتتحل على اتجاه النص نفسه، مش على اتجاه الواجهة.
                  textAlign: TextAlign.start,
                  textDirection: dir,
                  // سطر ثابت مهما اختلط عربي/لاتيني أو ظهر إيموجي: من غير
                  // `forceStrutHeight` السطر بيقفز لما يبقى فيه إيموجي.
                  strutStyle: _strut(style),
                  // الفراغ الزايد بيتوزّع افتراضيًا فوق أول سطر وتحت آخر
                  // سطر — وده اللي كان بيخلّي ارتفاع السطر 1.73 يبان واسع.
                  textHeightBehavior: _heightBehavior,
                ),
              ),
              // الوقت بينزل 2dp تحت خط أساس آخر سطر (مقاس من لقطة
              // المستخدم). سالب مش بيطوّل الفقاعة: المساحة دي موجودة
              // أصلاً في حشوة الـ5dp اللي تحت النص.
              PositionedDirectional(
                end: 0,
                bottom: -ChatTypography.timeBaselineOffset,
                child: meta,
              ),
            ],
          ),
        );
      },
    );
    // الكارت فوق النص، جوه الفقاعة.
    final Widget content = quote == null
        ? body
        : Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[quote!, body],
          );
    if (!long) return content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        content,
        GestureDetector(
          onTap: onToggleExpanded,
          child: Padding(
            padding: const EdgeInsets.only(top: Space.u2),
            child: Text(
              expanded ? 'اقرأ أقل' : 'اقرأ المزيد',
              style: TextStyle(
                fontSize: 12, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                fontWeight: FontWeight.w600,
                color: mine ? c.quoteOutBar : c.quoteInBar,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// قياس نص الرسالة على عرض معيّن: أوسع سطر، عرض آخر سطر، والارتفاع.
class _Metrics {
  const _Metrics(this.widest, this.last, this.height);

  final double widest;
  final double last;
  final double height;
}

/// كارت الاقتباس: عمود أخضر مستقيم بعرض [Space.u3] (3dp) بكامل الارتفاع على اليمين،
/// مقصوص بـ ClipRRect عشان مايلفّش حول الزوايا، والاسم فوق والنص سطر
/// واحد بيتقصّر بـ «…».
///
/// الاسم والنص بيوصلوا جاهزين من الشات (من الرسالة الأصلية أو من اللمحة
/// اللي اتحفظت مع الرد)، والقفز للأصل بيطلع كـ[onTap].
class ChatReplyQuote extends StatelessWidget {
  const ChatReplyQuote({
    super.key,
    required this.name,
    required this.text,
    required this.mine,
    required this.onTap,
  });

  final String name;
  final String text;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.u6),
        child: ClipRRect(
          // استدارة 4 زي واتساب، والبلوك نفسه على 4dp من حرف الفقاعة
          // (شوف حشوة الفقاعة في _bubble).
          borderRadius: BorderRadius.circular(Corners.small),
          child: ColoredBox(
            color: mine ? c.quoteOutBg : c.quoteInBg,
            child: IntrinsicHeight(
              child: Row(
        mainAxisSize: MainAxisSize.min,

                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // الشريط جوه الصبغة نفسها وبحشوة حواليه، فمش بيلمس
                  // الحواف المستديرة ولا بيبان كبسولة بره البلوك.
                  // الشريط 4dp وملزوق بحرف البطاقة (قياس من اللقطة:
                  // 11px = 4.2dp، وبينه وبين حرف الفقاعة 9px = 3.4dp).
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: Space.u4,
                      top: Space.u4,
                      bottom: Space.u4,
                    ),
                    child: Container(
                      width: Space.u4,
                      decoration: BoxDecoration(
                        // نفس لون الاسم بالظبط، زي واتساب: الشريط الرأسي
                        // والاسم بياخدوا لون التمييز (أخضر لرسايلك).
                        color: mine ? c.quoteOutBar : c.quoteInBar,
                        borderRadius: BorderRadius.circular(Corners.small),
                      ),
                    ),
                  ),
                  Flexible(
                    child: Padding(
                      // نفس حشوة البداية للاسم والنص: النص مش لازق في
                      // الشريط.
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.u4,
                        Space.u4,
                        Space.u8,
                        Space.u4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text.rich(
                            chatTextSpan(
                              name,
                              TextStyle(
                                fontSize: ChatTypography.quoteSenderSize, // design-lint: ok
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                                color: mine ? c.quoteOutSender : c.quoteInSender,
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: Space.u2),
                          Text.rich(
                            chatTextSpan(
                              text,
                              TextStyle(
                                fontSize: ChatTypography.quoteBodySize, // design-lint: ok
                                height: 1.3,
                                color: mine ? c.quoteOutBody : c.quoteInBody,
                              ),
                            ),
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// نص بخطين: العربي بخط الشات (Naskh) واللاتيني بخط الواجهة (Cairo).
///
/// Naskh عنده جليفات لاتيني، فالـfallback ما بيشتغلش أبدًا: الحرف موجود
/// في الخط الأول، فاللاتيني بيطلع بجليف سيريف وسط واجهة Cairo. فبنقسّم
/// النص مقاطع حسب نوع الحرف، وكل مقطع بياخد عيلته.
///
/// ده للودجتس اللي بتاخد النص جاهز (اسم المرسل والاقتباس): نص الرسالة نفسه
/// بيترسم بخط الشات زي ما هو.
TextSpan chatTextSpan(String text, TextStyle style) {
  final String rtlFamily = AppFonts.chatFontOverride ?? AppFonts.chatFamily;
  final List<InlineSpan> runs = <InlineSpan>[];
  final StringBuffer buffer = StringBuffer();
  TextDirection? current;

  void flush() {
    if (buffer.isEmpty) return;
    runs.add(
      TextSpan(
        text: buffer.toString(),
        style: current == TextDirection.ltr
            ? style.copyWith(fontFamily: AppFonts.family) // design-lint: ok (العربي بخط الشات واللاتيني بخط الواجهة — موثّق في AppFonts)
            : null,
      ),
    );
    buffer.clear();
  }

  for (final int rune in text.runes) {
    final TextDirection? dir = _strongDirectionOf(rune);
    if (dir != null && dir != current) {
      flush();
      current = dir;
    }
    buffer.writeCharCode(rune);
  }
  flush();

  return TextSpan(
      style: style.copyWith(fontFamily: rtlFamily), // design-lint: ok (نفس التقسيم: العربي بخط الشات واللاتيني بخط الواجهة)
      children: runs,
    );
}

/// اتجاه الحرف الواحد: RTL لحروف عبري/عربي/سرياني، LTR للاتيني/اليوناني/
/// الكيريلي، وnull لأي حرف محايد (أرقام، إيموجي، ترقيم).
TextDirection? _strongDirectionOf(int rune) {
  if ((rune >= 0x0590 && rune <= 0x08FF) ||
      (rune >= 0xFB1D && rune <= 0xFDFF) ||
      (rune >= 0xFE70 && rune <= 0xFEFF)) {
    return TextDirection.rtl;
  }
  if ((rune >= 0x41 && rune <= 0x5A) ||
      (rune >= 0x61 && rune <= 0x7A) ||
      (rune >= 0x00C0 && rune <= 0x024F) ||
      (rune >= 0x0370 && rune <= 0x04FF)) {
    return TextDirection.ltr;
  }
  return null;
}

/// شرائح التفاعلات المعلّقة على طرف الفقاعة.
///
/// زي واتساب: شيب صغير (24dp) لازق في **حرف الفقاعة السفلي**، نصه الأعلى
/// جوه الفقاعة وشويه لتحت، وإطاره رفيع (1dp) بلون خلفية الشات عشان يفصل
/// الشريحة عن الفقاعة من غير ما يبان كإطار أسود تقيل.
///
/// ودجت عرض بس: الأعداد والتفاعل بتاعي بيوصلوا جاهزين من الشات، والضغط
/// بيرجع للشات يعمل اللي هو عارفه.
class ChatReactionChips extends StatelessWidget {
  const ChatReactionChips({
    super.key,
    required this.counts,
    required this.mine,
    required this.onTap,
    required this.onLongPress,
  });

  /// قطر الشريحة — **مقاس من لقطتين حقيقيتين لواتساب** (76px على 1080
  /// = 29dp على شاشة 412dp). كان اتغيّر لـ24 من غير سبب مكتوب، والقاعدة
  /// عند عبدالله: مطابقة واتساب في المقاسات. الاختبار بيحرس الرقم ده.
  static const double diameter = 29;

  /// حلقة رفيعة بلون خلفية الشات حوالين الشريحة (6px على 1080 = 2.5dp).
  static const double ring = 2.5;

  /// المسافة بين شرايح متعددة.
  static const double gap = 4;

  /// الإيموجي وعدد اللي عملوه.
  final Map<String, int> counts;

  /// التفاعل بتاعي أنا، لو فيه.
  final String? mine;

  /// دوسة عادية: مين عمل التفاعل ده (زي واتساب).
  final ValueChanged<String> onTap;

  /// دوسة مطولة: احط/شيل تفاعلي.
  final ValueChanged<String> onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        for (final MapEntry<String, int> e in counts.entries)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: gap),
            child: _chip(context, c, e.key, e.value),
          ),
      ],
    );
  }

  Widget _chip(
    BuildContext context,
    AppChatColors c,
    String emoji,
    int count,
  ) {
    final bool selected = mine == emoji;
    // الرقم بيتعرض من ٢ وطالع بس: واتساب مابيحطش «١» جنب الإيموجي.
    final bool withCount = count > 1;
    // الـGestureDetector بره الأنيميشن المشغول بـkey: لو المفتاح اتغيّر
    // فوقه (تفاعل جديد وصل والصباع على الشريحة) الودجت كانت بتتبني من
    // جديد والضغطة بتتلغي.
    return GestureDetector(
      onTap: () => onTap(emoji),
      onLongPress: () => onLongPress(emoji),
      child: TweenAnimationBuilder<double>(
        key: ValueKey<String>('reaction-$emoji-$count-$selected'),
        tween: Tween<double>(begin: 0.6, end: 1),
        duration: context.motion.normal,
        curve: context.motion.popCurve,
        builder: (BuildContext ctx, double scale, Widget? child) =>
            Transform.scale(scale: scale, child: child),
        child: Container(
          constraints: const BoxConstraints(minWidth: diameter, minHeight: diameter),
          padding: EdgeInsetsDirectional.symmetric(
            horizontal: withCount ? Space.u6 : 0,
          ),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            // لون شريحة واتساب المقاس من اللقطة: #1F272A (نفس الوارد).
            color: selected ? c.reactionSelectedBg : c.incomingBubble,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(
              // الحلقة بلون خلفية الشات في الحالتين — دي اللي بتفصل
              // الشريحة عن الفقاعة، زي اللقطة بالظبط. تفاعلي أنا بيتعلّم
              // بلون الشريحة نفسها مش بحلقة ملوّنة.
              color: c.chatBackground,
              width: ring,
            ),
          ),
          child: Text(
            withCount ? '$emoji ${Ar.number(count)}' : emoji,
            style: TextStyle(
              fontSize: withCount ? 10 : 13, // design-lint: ok (مقاس الشيب الصغير)
              fontWeight: FontWeight.w600,
              height: 1.0,
              // الشريحة المختارة نصها `reactionSelectedText` (onPrimary):
              // النص الأساسي على الأخضر الفاتح كان 1.70:1 — تحت 4.5 بكتير.
              // التوكن كان موجود ومش مستخدم. عليه 8.96:1.
              color: selected ? c.reactionSelectedText : c.reactionText,
            ),
          ),
        ),
      ),
    );
  }
}

/// أول حرف «قوي» في النص هو اللي بيحدد اتجاه الفقاعة — نفس اللي واتساب
/// بيعمله. الأرقام والإيموجي وعلامات الترقيم محايدة في خوارزمية الـbidi،
/// فمش بتحدد اتجاه؛ نص كله محايد بيرجع لاتجاه الواجهة.
final RegExp _firstStrongChar = RegExp(
  // RTL: عبري، عربي، سرياني، والصور التقديمية بتاعتهم.
  '[\u0590-\u08FF\uFB1D-\uFDFF\uFE70-\uFEFF]'
  // LTR: لاتيني (بالإضافات) ويوناني وكيريلي.
  '|[A-Za-z\u00C0-\u024F\u0370-\u04FF]',
);

TextDirection _bubbleDirection(String text, TextDirection fallback) {
  final Match? first = _firstStrongChar.firstMatch(text);
  if (first == null) return fallback;
  final int rune = first[0]!.runes.first;
  final bool rtl =
      (rune >= 0x0590 && rune <= 0x08FF) ||
      (rune >= 0xFB1D && rune <= 0xFDFF) ||
      (rune >= 0xFE70 && rune <= 0xFEFF);
  return rtl ? TextDirection.rtl : TextDirection.ltr;
}


/// نص الفقاعة مع روابط قابلة للدوس.
///
/// قبل كده كان `Text.rich` عادي، فأي لينك جوه رسالة كان حروف ميّتة. الودجت
/// دي بتملك الـ`TapGestureRecognizer`s بنفسها: واحد لكل لينك، بيتعمل مرة
/// واحدة، وبيتعمله `dispose` مع الودجت — مش واحد لكل rebuild.
///
/// الضغط المطوّل والتحديد بره الودجت دي: الـrecognizer بيمسك الضغط على
/// اللينك بس، فقائمة الضغط المطوّل اللي على الفقاعة بتفضل شغالة زي ما هي.
class _LinkText extends StatefulWidget {
  const _LinkText({
    required this.text,
    required this.style,
    required this.linkStyle,
    required this.maxLines,
    required this.overflow,
    required this.textAlign,
    required this.textDirection,
    required this.strutStyle,
    required this.textHeightBehavior,
    this.onOpenLink,
  });

  final String text;
  final TextStyle style;
  final TextStyle linkStyle;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign textAlign;
  final TextDirection textDirection;
  final StrutStyle strutStyle;
  final TextHeightBehavior textHeightBehavior;

  /// للاختبارات: بديل عن فتح المتصفح. في التطبيق بيبقى `launchUrl`.
  final Future<void> Function(String url)? onOpenLink;

  @override
  State<_LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<_LinkText> {
  final Map<String, TapGestureRecognizer> _recognizers =
      <String, TapGestureRecognizer>{};

  @override
  void dispose() {
    for (final TapGestureRecognizer recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _recognizerFor(String url) =>
      _recognizers.putIfAbsent(
        url,
        () => TapGestureRecognizer()..onTap = () => _open(url),
      );

  /// لينك مش بيفتح (مفيش متصفح، صيغة غلط، صلاحية) ما بيكسرش الشاشة.
  Future<void> _open(String url) async {
    final Future<void> Function(String url) opener =
        widget.onOpenLink ?? openLinkExternally;
    try {
      await opener(url);
    } catch (_) {
      // مقصود: فشل الفتح مش خطأ في المحادثة.
    }
  }

  TextSpan _span() {
    final List<LinkRun> runs = splitLinks(widget.text);
    if (!runs.any((LinkRun run) => run.isLink)) {
      return chatTextSpan(widget.text, widget.style);
    }
    return TextSpan(
      style: widget.style,
      children: <InlineSpan>[
        for (final LinkRun run in runs)
          if (run.isLink)
            TextSpan(
              // displayText فيها WORD JOINER بعد `://` عشان اللينك ما
              // يتكسرش بعد الـscheme. وbreakableLinkText بتحط فواصل صفرية
              // عند `/` و`.` في المسار، فالسطر بينكسر جوه المسار بدل ما
              // `https://` يقف لوحده. الـrecognizer بياخد text النضيف.
              text: breakableLinkText(run.displayText),
              style: widget.linkStyle,
              recognizer: _recognizerFor(run.text),
            )
          else
            chatTextSpan(run.text, widget.style),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      _span(),
      maxLines: widget.maxLines,
      overflow: widget.overflow,
      textAlign: widget.textAlign,
      textDirection: widget.textDirection,
      strutStyle: widget.strutStyle,
      textHeightBehavior: widget.textHeightBehavior,
    );
  }
}

/// فتح لينك بره التطبيق. `www.` من غير بروتوكول بياخد `https`.
Future<void> openLinkExternally(String url) async {
  final String normalized = url.startsWith('www.') ? 'https://$url' : url;
  final Uri? uri = Uri.tryParse(normalized);
  if (uri == null) return;
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}
