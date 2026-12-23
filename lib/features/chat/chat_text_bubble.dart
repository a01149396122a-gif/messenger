import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/models/message.dart';
import '../../theme/tokens.dart';

/// فقاعة النص.
///
/// ودجت عرض بس: الوقت والتكات بيوصلوا كـ[meta] جاهز من الشات، وعرضهم
/// ([metaWidth]) وستايلهم ([metaStyle]) كذلك — عشان الفقاعة ما تحتاجش
/// تعرف حاجة عن حالة القراءة ولا عن المخزون.
///
/// الوقت مش جوه النص: النص بيتقاس بعرضه الكامل، والوقت بيتحط على حرف
/// النهاية في آخر سطر (شوف التخطيط تحت). مفيش WidgetSpan خالص.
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
  });

  final ChatMessage message;
  final bool mine;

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

  /// أطول من كده بيتقصّر مع «اقرأ المزيد».
  static const int _longChars = 700;
  static const int _longLines = 10;
  static const int _collapsedLines = 10;

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    // الرسالة المحذوفة بتتعرض بنص ثابت بدل المحتوى، وبنفس مكانها في القايمة.
    final text = message.isDeleted ? 'رسالة محذوفة' : message.content;
    // مقاسات نص الرسالة محليًا لحد ما التوكنز تتحدّث من صاحبها:
    // Naskh 16 / 1.5، وtracking صفر (أي tracking بيقطع الوصل العربي).
    final style = TextStyle(
      fontSize: 16, // design-lint: ok (نص الرسالة 16sp محلي لحد ما التوكنز تتحدّث)
      fontWeight: ChatTypography.messageWeight,
      height: 1.5, // design-lint: ok (ارتفاع السطر 1.5 للنص العربي)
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
    // فاصل بين آخر سطر والميتا (الميتا بقت صف منفصل).
    const double metaStackGap = Space.u4;
    // الميتا جنب آخر كلمة محتاجة فاصل أوسع من اللي تحت النص.
    const double metaInlineGap = Space.u8;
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
        final double metaH =
            (metaStyle.fontSize ?? 11) * (metaStyle.height ?? 1.2);
        double lastLine = 0; // ignore: unused_local_variable
        double widest = 0;
        double textH = 0;
        // عرض الفقاعة النهائي (أوسع سطر أو عرض الميتا، ومحدود بالمتاح).
        double full = 0;
        if (avail.isFinite && avail > 0) {
          final TextPainter tp = TextPainter(
            text: TextSpan(text: text, style: measureStyle),
            // RTL صريح: في RTL عرض آخر سطر هو اللي نحسب بيه، مش left.
            textDirection: TextDirection.rtl,
            maxLines: maxLines,
            textAlign: TextAlign.start,
            textScaler: scaler,
          )..layout(maxWidth: avail);
          final List<LineMetrics> metrics = tp.computeLineMetrics();
          for (final LineMetrics m in metrics) {
            lastLine = m.width;
            if (m.width > widest) widest = m.width;
          }
          textH = tp.height;
        }
        // الوقت والعلامات في آخر سطر، زي واتساب — مش صف لوحده تحته.
        //
        // الشرط: آخر سطر + مساحة الميتا لازم يسعوا في العرض المتاح. لو
        // آخر سطر مليان (نص طويل)، الميتا بتنزل صف لوحدها زي الأول — أحسن
        // من إنها تغطي كلمة أو تتقص.
        //
        // العرض النهائي = max(أوسع سطر، آخر سطر + الميتا). وده ≥ أوسع سطر،
        // فالنص مش هيعيد اللف لما يتقاس على العرض الجديد — اللف مستقر.
        bool metaInline = false;
        if (avail.isFinite && avail > 0) {
          final double withMeta = lastLine + measuredMeta + metaInlineGap;
          metaInline = withMeta <= avail;
          full = metaInline ? math.max(widest, withMeta) : math.min(widest, avail);
          if (full < measuredMeta && !metaInline) full = measuredMeta;
          if (full > avail) full = avail;
          if (full < 1) full = avail;
        }
        final double height = full.isFinite && full > 0
            ? (metaInline ? textH : textH + metaStackGap + metaH)
            : textH;
        return SizedBox(
          width: full.isFinite ? full : null,
          height: full.isFinite && height > 0 ? height : null,
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              PositionedDirectional(
                start: 0,
                end: 0,
                top: 0,
                child: Text(
                  text,
                  style: style,
                  maxLines: maxLines,
                  overflow: overflow,
                  textAlign: TextAlign.start,
                ),
              ),
              PositionedDirectional(
                end: 0,
                bottom: 0,
                child: meta,
              ),
            ],
          ),
        );
      },
    );
    if (!long) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        body,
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

/// كارت الاقتباس: عمود أخضر مستقيم بعرض 3.5 بكامل الارتفاع على اليمين،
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
          borderRadius: BorderRadius.circular(Radii.r10),
          child: ColoredBox(
            color: mine ? c.quoteOutBg : c.quoteInBg,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  // الشريط جوه الصبغة نفسها وبحشوة حواليه، فمش بيلمس
                  // الحواف المستديرة ولا بيبان كبسولة بره البلوك.
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: Space.u6,
                      top: Space.u3,
                      bottom: Space.u3,
                    ),
                    child: Container(
                      width: Space.u3,
                      decoration: BoxDecoration(
                        color: context.colors.accentGold,
                        borderRadius: BorderRadius.circular(Radii.r2),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Padding(
                      // نفس حشوة البداية للاسم والنص: النص مش لازق في
                      // الشريط.
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.u8,
                        Space.u6,
                        Space.u10,
                        Space.u8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: ChatTypography.quoteSenderSize, // design-lint: ok
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: mine
                                  ? context.colors.accentGoldOnBubbleOut
                                  : c.quoteInSender,
                            ),
                          ),
                          const SizedBox(height: Space.u2),
                          Text(
                            text,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: ChatTypography.quoteBodySize, // design-lint: ok
                              height: 1.3,
                              color: mine ? c.quoteOutBody : c.quoteInBody,
                            ),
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

/// شرائح التفاعلات تحت الفقاعة.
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

  /// الإيموجي وعدد اللي عملوه.
  final Map<String, int> counts;

  /// التفاعل بتاعي أنا، لو فيه.
  final String? mine;

  /// دوسة عادية: احط/شيل تفاعلي.
  final ValueChanged<String> onTap;

  /// دوسة مطولة: مين عمل التفاعل ده.
  final ValueChanged<String> onLongPress;

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: Space.u4),
      child: Wrap(
        spacing: 4,
        children: counts.entries.map((e) {
          final selected = mine == e.key;
          // الشريحة بتنبض لما تظهر أو يتغير عددها (popCurve).
          // الـGestureDetector بره الأنيميشن المشغول بـkey: لو المفتاح
          // اتغيّر فوقه (تفاعل جديد وصل والصباع على الشريحة) الودجت كانت
          // بتتبني من جديد والضغطة بتتلغي.
          return GestureDetector(
            onTap: () => onTap(e.key),
            onLongPress: () => onLongPress(e.key),
            child: TweenAnimationBuilder<double>(
              key: ValueKey<String>('reaction-${e.key}-${e.value}-$selected'),
              tween: Tween<double>(begin: 0.6, end: 1),
              duration: context.motion.normal,
              curve: context.motion.popCurve,
              builder: (context, scale, child) => Transform.scale(
                scale: scale,
                child: child,
              ),
              child: Container(
                // المواصفة: شارة التفاعلات 24 على الأقل.
                constraints: const BoxConstraints(
                  minHeight: Space.u24,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.u8,
                  vertical: Space.u1,
                ),
                decoration: BoxDecoration(
                  color: selected ? c.reactionSelectedBg : c.reactionBg,
                  borderRadius: BorderRadius.circular(Radii.pill),
                  border: Border.all(
                    color: selected
                        ? context.colors.accentGold
                        : context.colors.accentGoldBorder,
                  ),
                ),
                child: Text(
                  '${e.key} ${e.value}',
                  style: TextStyle(
                    fontSize: 12, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                    color: selected ? c.reactionSelectedText : c.reactionText,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
