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
    this.minWidth = 0,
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

  @override
  Widget build(BuildContext context) {
    final c = AppChatColors.of(context);
    // الرسالة المحذوفة بتتعرض بنص ثابت بدل المحتوى، وبنفس مكانها في القايمة.
    final text = message.isDeleted ? 'رسالة محذوفة' : message.content;
    // مقاسات نص الرسالة محليًا لحد ما التوكنز تتحدّث من صاحبها:
    // Naskh 16 / 1.5، وtracking صفر (أي tracking بيقطع الوصل العربي).
    final style = TextStyle(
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
        // الآلية (نفس واتساب): الوقت بيبقى **دايمًا** في آخر سطر، والنص
        // بيتلفّ حواليه. الطريقة: بنحط `WidgetSpan` فاضي بعرض الوقت في
        // آخر النص، فالمحرك بيلفّ الكلام حول المساحة دي — يعني لو آخر كلمة
        // واخدة السطر لآخره، الكلمة بتنزل سطر جديد والوقت يقعد مكانه.
        //
        // قبل كده كنا بنقيس، ولو الوقت مالاقاش مكان كنا بنرميه في صف لوحده
        // تحت النص — وده اللي كان بيطوّل كل فقاعة سطر كامل.
        double full = 0;

        final double metaSlot = measuredMeta + _metaGap;

        /// النص + مساحة الوقت في آخره. `WidgetSpan` فاضي بعرض الوقت بيخلّي
        /// المحرك يلفّ الكلام حوله، فالوقت بيقعد في آخر سطر دايماً.
        ///
        /// القياس بيتم على النص **من غير** الـWidgetSpan: `TextPainter`
        /// بيرفض يقيس `WidgetSpan` برّه شجرة الودجت (assert على
        /// `dimensions`). فالارتفاع الحقيقي بييجي من الودجت نفسه وقت
        /// الرسم، وإحنا بنحسب العرض بس.
        InlineSpan buildSpan() => TextSpan(
              text: text,
              style: style,
              children: <InlineSpan>[
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SizedBox(width: metaSlot, height: metaH),
                ),
              ],
            );

        _Metrics measureAt(double width) {
          final TextPainter tp = TextPainter(
            text: TextSpan(text: text, style: measureStyle),
            // RTL صريح: في RTL عرض آخر سطر هو اللي نحسب بيه، مش left.
            textDirection: TextDirection.rtl,
            maxLines: maxLines,
            textAlign: TextAlign.start,
            textScaler: scaler,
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
          final _Metrics m = measureAt(avail);
          // العرض = أوسع سطر، أو آخر سطر + مساحة الوقت لو الوقت هو اللي
          // بيحدد العرض (عشان الفقاعة تحضنه بدل ما تسيبه يطفو).
          full = math.min(avail, math.max(math.max(m.widest, m.last + metaSlot), minWidth));
          if (full < 1) full = avail;
        }
        return SizedBox(
          width: full.isFinite ? full : null,
          // النص هو الطفل غير الموضّع، فالـStack بياخد ارتفاعه منه؛ الوقت
          // بيتحط فوق المساحة المحجوزة في آخر سطر.
          child: Stack(
            clipBehavior: Clip.none,
            children: <Widget>[
              Text.rich(
                buildSpan(),
                maxLines: maxLines,
                overflow: overflow,
                textAlign: TextAlign.start,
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
                        // نفس لون الاسم بالظبط، زي واتساب: الشريط الرأسي
                        // والاسم بياخدوا لون التمييز (أخضر لرسايلك).
                        color: mine ? c.quoteOutBar : c.quoteInBar,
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
                              color: mine ? c.quoteOutSender : c.quoteInSender,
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
