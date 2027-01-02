import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../domain/models/poll.dart';
import '../../theme/tokens.dart';

/// نص عدد الأصوات بصيغة عربية سليمة: «صوت واحد»، «صوتان»، «٣ أصوات»،
/// «١١ صوت».
///
/// الرقم بيتحوّل بـ[Ar.number] — أي رقم لاتيني في واجهة عربية مرفوض
/// (`test/numerals_test.dart`).
String pollVotesLabel(int count) {
  if (count <= 0) return 'مفيش أصوات';
  if (count == 1) return 'صوت واحد';
  if (count == 2) return 'صوتان';
  if (count >= 3 && count <= 10) return '${Ar.number(count)} أصوات';
  return '${Ar.number(count)} صوت';
}

/// نص عدد المصوّتين: «مشارك واحد»، «مشاركان»، «٣ مشاركين»، «١١ مشارك».
String pollVotersLabel(int count) {
  if (count <= 0) return 'مفيش مشاركين';
  if (count == 1) return 'مشارك واحد';
  if (count == 2) return 'مشاركان';
  if (count >= 3 && count <= 10) return '${Ar.number(count)} مشاركين';
  return '${Ar.number(count)} مشارك';
}

/// جسم فقاعة الاستطلاع جوه فقاعة الشات.
///
/// الشكل من واتساب أندرويد: السؤال فوق، وكل خيار صف بحد مدوّر وأيقونة
/// اختيار (دائرة للخيار الواحد ومربع للمتعدد). قبل التصويت الخيارات بس —
/// مفيش نسب، زي واتساب. بعد التصويت (أو بعد الإغلاق) بيظهر تحت كل خيار
/// شريط نسبة رفيع والنسبة نفسها على الشمال، والخيار اللي اخترته بياخد
/// حدود بلون الأكسنت وأيقونة محددة.
///
/// الودجت عرض بس: الحالة والنداءات جايين من شاشة المحادثة، والوقت والتكات
/// بيوصلوا جاهزين في [meta] عشان الفقاعة ما تعرفش حاجة عن القراءة.
class PollBubble extends StatelessWidget {
  const PollBubble({
    super.key,
    required this.poll,
    required this.mine,
    required this.meta,
    required this.now,
    required this.onVote,
    required this.onViewVotes,
    this.busy = false,
  });

  /// الاستطلاع. null = لسه بيتحمّل (الرسالة موجودة والبيانات لأ).
  final Poll? poll;

  /// الرسالة دي صادر مني؟ (بيغيّر ألوان النص والحدود)
  final bool mine;

  /// الوقت وعلامة القراءة — من [_meta] في شاشة المحادثة.
  final Widget meta;

  /// ساعة السيرفر المقدّرة: بيها بنعرف الاستطلاع قفل ولا لأ.
  final DateTime now;

  /// ضغطة على خيار. الشاشة هي اللي بتحدّث وتبعت للسيرفر.
  final ValueChanged<String> onVote;

  /// «شوف الأصوات».
  final VoidCallback onViewVotes;

  /// فيه طلب تصويت في الطريق: الخيارات ما بتتقبلش لمس، وفيه مؤشر صغير.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final AppChatColors c = AppChatColors.of(context);
    final Color textColor = mine ? c.outgoingText : c.incomingText;
    final Color muted = c.secondaryText;
    final Color accent = c.sendBtnBg;
    final Poll? data = poll;

    final TextStyle questionStyle = context.chatMessageText.copyWith(
      color: textColor,
      fontWeight: FontWeight.w600,
    );
    final TextStyle optionStyle = context.chatMessageText.copyWith(
      color: textColor,
    );
    final TextStyle metaLineStyle = context.typography.badge.copyWith(
      color: muted,
    );

    if (data == null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'استطلاع رأي',
            style: context.typography.badge.copyWith(
              color: accent,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: Space.u4),
          Text('بيتحمّل الاستطلاع…', style: optionStyle),
        ],
      );
    }

    final bool showResults = data.iVoted || data.isClosedAt(now);
    final bool closed = data.isClosedAt(now);
    final List<PollOption> options = data.sortedOptions;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(data.question, style: questionStyle),
        const SizedBox(height: Space.u8),
        for (final PollOption option in options)
          Padding(
            padding: const EdgeInsetsDirectional.only(bottom: Space.u6),
            child: _PollOptionRow(
              option: option,
              allowMultiple: data.allowMultiple,
              selected: data.isMine(option.id),
              showResults: showResults,
              percent: data.percentFor(option),
              hasVotes: data.hasVotes,
              textColor: textColor,
              muted: muted,
              accent: accent,
              border: c.inputFieldBorder,
              textStyle: optionStyle,
              percentStyle: metaLineStyle,
              // مقفول أو فيه طلب في الطريق: اللمس ما بيعملش حاجة، والشكل
              // بيفضل زي ما هو (مفيش تغيير نوع الودجت وسط اللمس).
              onTap: (closed || busy) ? null : () => onVote(option.id),
            ),
          ),
        const SizedBox(height: Space.u2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: Space.u6),
                child: SizedBox(
                  width: Space.u10,
                  height: Space.u10,
                  child: CircularProgressIndicator(
                    strokeWidth: Sizes.spinnerStroke,
                    color: accent,
                  ),
                ),
              ),
            Flexible(
              child: Text(
                _footerLabel(data, closed: closed, showResults: showResults),
                style: metaLineStyle.copyWith(
                  color: (showResults && data.hasVotes && !closed)
                      ? accent
                      : muted,
                ),
              ),
            ),
            if (data.hasVotes) ...<Widget>[
              const SizedBox(width: Space.u8),
              Text(
                '· ${pollVotesLabel(data.totalVotes)}',
                style: metaLineStyle,
              ),
            ],
            const SizedBox(width: Space.u8),
            meta,
          ],
        ),
      ],
    );
  }

  /// سطر الحالة تحت الخيارات: «شوف الأصوات» بعد ما يبقى فيه أصوات،
  /// «اضغط على خيار للتصويت» قبل كده، و«انتهى الاستطلاع» بعد الإغلاق.
  String _footerLabel(Poll data, {required bool closed, required bool showResults}) {
    if (closed) return 'انتهى الاستطلاع';
    if (showResults && data.hasVotes) return 'شوف الأصوات';
    if (data.iVoted) return 'شوف الأصوات';
    return 'اضغط على خيار للتصويت';
  }
}

/// صف خيار واحد: أيقونة اختيار + النص + (بعد التصويت) النسبة وشريطها.
class _PollOptionRow extends StatelessWidget {
  const _PollOptionRow({
    required this.option,
    required this.allowMultiple,
    required this.selected,
    required this.showResults,
    required this.percent,
    required this.hasVotes,
    required this.textColor,
    required this.muted,
    required this.accent,
    required this.border,
    required this.textStyle,
    required this.percentStyle,
    required this.onTap,
  });

  final PollOption option;
  final bool allowMultiple;
  final bool selected;
  final bool showResults;
  final int percent;
  final bool hasVotes;
  final Color textColor;
  final Color muted;
  final Color accent;
  final Color border;
  final TextStyle textStyle;
  final TextStyle percentStyle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final IconData icon;
    if (selected) {
      icon = allowMultiple
          ? Icons.check_box_rounded
          : Icons.radio_button_checked_rounded;
    } else {
      icon = allowMultiple
          ? Icons.check_box_outline_blank_rounded
          : Icons.radio_button_unchecked_rounded;
    }

    return Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(Corners.medium),
      child: InkWell(
        borderRadius: BorderRadius.circular(Corners.medium),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u10,
            vertical: Space.u8,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(Corners.medium),
            border: Border.all(
              color: selected ? accent : border,
              width: Sizes.borderWidth,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    icon,
                    size: Sizes.iconSm,
                    color: selected ? accent : muted,
                  ),
                  const SizedBox(width: Space.u8),
                  Expanded(
                    child: Text(
                      option.text,
                      style: textStyle,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (showResults) ...<Widget>[
                    const SizedBox(width: Space.u8),
                    Text('${Ar.number(percent)}٪', style: percentStyle),
                  ],
                ],
              ),
              if (showResults && hasVotes) ...<Widget>[
                const SizedBox(height: Space.u6),
                SizedBox(
                  height: Space.u3,
                  width: double.infinity,
                  child: Stack(
                    children: <Widget>[
                      Positioned.fill(
                        child: ColoredBox(color: muted.withValues(alpha: Opacities.a25)),
                      ),
                      Positioned.fill(
                        child: FractionallySizedBox(
                          alignment: AlignmentDirectional.centerStart,
                          widthFactor: (percent / 100).clamp(0.0, 1.0),
                          child: ColoredBox(color: accent),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
