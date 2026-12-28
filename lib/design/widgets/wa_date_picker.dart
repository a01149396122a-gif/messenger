import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';
import '../numerals.dart';

/// منتقي التاريخ بتاع البحث جوه المحادثة — من قسم (م-٣) في مرجع التصميم:
///
/// - قايمة منسدلة عرضها 330، بتطلع تحت زرار التقويم.
/// - سطر الشهر «ديسمبر ٢٠٢٦» 14/600 في النص، وجنبه < > للتنقّل.
/// - سطر أيام الأسبوع القصيرة (سبت … أحد) من اليمين للشمال.
/// - شبكة 7 أعمدة، خلية 44×40، النهاردة دايرة خضرا مليانة، وأيام
///   الشهر اللي قبله/بعده باهتة.
///
/// بيرجّع اليوم المختار (من غير وقت) أو null لو اتقفل.
Future<DateTime?> showWaDatePicker(
  BuildContext context, {
  GlobalKey? anchorKey,
  DateTime? initial,
  DateTime? firstDate,
  DateTime? lastDate,
}) async {
  final DateTime today = DateUtils.dateOnly(DateTime.now());
  final DateTime first = DateUtils.dateOnly(firstDate ?? DateTime(today.year - 5));
  final DateTime last = DateUtils.dateOnly(lastDate ?? today);

  // المكان: تحت الزرار اللي فتحه، وبيتظبّط لو خرج بره الشاشة.
  final Size screen = MediaQuery.sizeOf(context);
  final EdgeInsets safe = MediaQuery.paddingOf(context);
  Rect anchor = Rect.zero;
  final BuildContext? anchorContext = anchorKey?.currentContext;
  if (anchorContext != null) {
    final RenderObject? box = anchorContext.findRenderObject();
    if (box is RenderBox && box.hasSize && box.attached) {
      anchor = box.localToGlobal(Offset.zero) & box.size;
    }
  }
  final double cardWidth = WaDatePicker.width;
  final bool anchored = anchor != Rect.zero;
  final double maxLeft = screen.width - cardWidth - safe.right - Space.u8;
  final double minLeft = safe.left + Space.u8;
  final double wantedLeft =
      anchored ? anchor.left : (screen.width - cardWidth) / 2;
  final double left = maxLeft <= minLeft
      ? minLeft
      : wantedLeft.clamp(minLeft, maxLeft).toDouble();
  final double minTop = safe.top + Space.u8;
  final double maxTop = screen.height - safe.bottom - Space.u8;
  final double wantedTop = anchored ? anchor.bottom + Space.u8 : screen.height * 0.25;
  final double top = maxTop <= minTop
      ? minTop
      : wantedTop.clamp(minTop, maxTop).toDouble();

  final DateTime? picked = await showGeneralDialog<DateTime>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق منتقي التاريخ',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 120), // design-lint: ok (ظهور قايمة، مش حركة محتوى)
    pageBuilder: (BuildContext context, Animation<double> a, Animation<double> b) {
      return Stack(
        children: <Widget>[
          Positioned(
            left: left,
            top: top,
            width: cardWidth,
            child: Material(
              color: Colors.transparent,
              child: WaDatePickerCard(
                initial: initial ?? today,
                firstDate: first,
                lastDate: last,
                onPicked: (DateTime day) => Navigator.of(context).pop(day),
                onCancel: () => Navigator.of(context).pop(),
              ),
            ),
          ),
        ],
      );
    },
  );
  return picked == null ? null : DateUtils.dateOnly(picked);
}

/// كارت التقويم نفسه. مفصول عن [showWaDatePicker] عشان يتست من غير
/// حوار.
class WaDatePickerCard extends StatefulWidget {
  const WaDatePickerCard({
    super.key,
    required this.initial,
    required this.firstDate,
    required this.lastDate,
    required this.onPicked,
    required this.onCancel,
  });

  final DateTime initial;
  final DateTime firstDate;
  final DateTime lastDate;
  final ValueChanged<DateTime> onPicked;
  final VoidCallback onCancel;

  @override
  State<WaDatePickerCard> createState() => _WaDatePickerCardState();
}

class _WaDatePickerCardState extends State<WaDatePickerCard> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    _selected = DateUtils.dateOnly(widget.initial);
    _month = DateTime(_selected.year, _selected.month);
  }

  void _shiftMonth(int delta) {
    final DateTime next = DateTime(_month.year, _month.month + delta);
    // مفيش تنقّل لبره المدى المسموح.
    if (next.isAfter(DateTime(widget.lastDate.year, widget.lastDate.month))) {
      return;
    }
    if (next.isBefore(DateTime(widget.firstDate.year, widget.firstDate.month))) {
      return;
    }
    setState(() => _month = next);
  }

  /// رقم عمود اليوم في أسبوع بيبدأ سبت (سبت = ٠ … جمعة = ٦)، لأن الشبكة
  /// بتترسم من اليمين للشمال.
  static int _column(DateTime day) => (day.weekday - DateTime.saturday + 7) % 7;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.p;
    final DateTime today = DateUtils.dateOnly(DateTime.now());
    final int daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final int lead = _column(DateTime(_month.year, _month.month, 1));
    final List<DateTime> cells = <DateTime>[
      // أيام الشهر اللي قبله (باهتة، ومش قابلة للاختيار).
      for (int i = lead; i > 0; i--)
        DateTime(_month.year, _month.month, 1 - i),
      for (int d = 1; d <= daysInMonth; d++)
        DateTime(_month.year, _month.month, d),
    ];
    // بنكمّل آخر أسبوع بأيام الشهر اللي بعده.
    while (cells.length % 7 != 0) {
      final DateTime lastCell = cells.last;
      cells.add(DateTime(lastCell.year, lastCell.month, lastCell.day + 1));
    }

    final bool canBack = _month.isAfter(
      DateTime(widget.firstDate.year, widget.firstDate.month),
    );
    final bool canForward = _month.isBefore(
      DateTime(widget.lastDate.year, widget.lastDate.month),
    );

    return Container(
      key: const Key('wa-date-picker'),
      decoration: BoxDecoration(
        color: palette.elevated,
        borderRadius: BorderRadius.circular(Radii.r12),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: palette.scrim.withValues(alpha: Opacities.a40),
            blurRadius: Space.u16,
            offset: const Offset(0, Space.u4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(Space.u12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              _MonthArrow(
                icon: Icons.chevron_left,
                tooltip: 'الشهر اللي بعده',
                onTap: canForward ? () => _shiftMonth(1) : null,
              ),
              Expanded(
                child: Text(
                  Ar.monthYear(_month),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: palette.textPrimary,
                  ),
                ),
              ),
              _MonthArrow(
                icon: Icons.chevron_right,
                tooltip: 'الشهر اللي قبله',
                onTap: canBack ? () => _shiftMonth(-1) : null,
              ),
            ],
          ),
          const SizedBox(height: Space.u8),
          Row(
            children: <Widget>[
              for (final String day in Ar.shortWeekdays)
                Expanded(
                  child: Center(
                    child: Text(
                      day,
                      style: TextStyle(
                        fontSize: 11,
                        color: palette.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.u4),
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints c) {
              final double cellWidth = c.maxWidth / 7;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  for (int row = 0; row < cells.length ~/ 7; row++)
                    Row(
                      children: <Widget>[
                        for (int col = 0; col < 7; col++)
                          SizedBox(
                            width: cellWidth,
                            height: WaDatePicker.cellHeight,
                            child: _DayCell(
                              day: cells[row * 7 + col],
                              month: _month,
                              today: today,
                              selected: DateUtils.isSameDay(
                                cells[row * 7 + col],
                                _selected,
                              ),
                              enabled: !cells[row * 7 + col].isBefore(widget.firstDate) &&
                                  !cells[row * 7 + col].isAfter(widget.lastDate),
                              onTap: () => setState(
                                () => _selected = DateUtils.dateOnly(
                                  cells[row * 7 + col],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: Space.u8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: <Widget>[
              TextButton(
                onPressed: widget.onCancel,
                child: const Text('إلغاء'),
              ),
              TextButton(
                onPressed: () => widget.onPicked(_selected),
                child: const Text('تم'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MonthArrow extends StatelessWidget {
  const _MonthArrow({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.p;
    return IconButton(
      onPressed: onTap,
      tooltip: tooltip,
      icon: Icon(icon, size: Sizes.iconMd),
      color: onTap == null
          ? palette.textMuted.withValues(alpha: Opacities.a40)
          : palette.textSecondary,
      constraints: const BoxConstraints(
        minWidth: Space.u32,
        minHeight: Space.u32,
      ),
      padding: EdgeInsets.zero,
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.month,
    required this.today,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final DateTime day;
  final DateTime month;
  final DateTime today;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.p;
    final bool inMonth = day.month == month.month && day.year == month.year;
    final bool isToday = DateUtils.isSameDay(day, today);
    final bool highlighted = selected || isToday;
    final Color textColor = !inMonth
        ? palette.textSecondary.withValues(alpha: Opacities.a40)
        : highlighted
            ? palette.bg
            : enabled
                ? palette.textPrimary
                : palette.textMuted;

    return Semantics(
      button: true,
      selected: selected,
      label: Ar.dayLabel(day, now: today),
      child: InkResponse(
        onTap: enabled ? onTap : null,
        radius: WaDatePicker.selectedDiameter / 2,
        child: Center(
          child: Container(
            width: WaDatePicker.selectedDiameter,
            height: WaDatePicker.selectedDiameter,
            alignment: Alignment.center,
            decoration: highlighted
                ? BoxDecoration(
                    color: palette.accent,
                    shape: BoxShape.circle,
                  )
                : null,
            child: Text(
              Ar.number(day.day),
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                color: textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
