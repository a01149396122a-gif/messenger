import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';
import './rs_chevron.dart';

/// صف مسطّح زي صفوف واتساب: أيقونة، عنوان، سطر شرح، وحاجة على الطرف.
///
/// مش `ListTile`: ده بيفرض لون خلفية للأيقونة وحد أدنى ٤٨ وحشوة جاهزة،
/// واحنا عايزين أيقونة عريانة على الخلفية (مفيش دايرة رمادية)، وارتفاع
/// بين [Sizes.rowMinHeight] و[Sizes.rowMaxHeight] (وقابل للتغيير لصف
/// المحادثة اللي أدناه ٧٦)، وموجة ضغط من [AppPalette.accent] بغطاء خفيف
/// بدل الرمادي الافتراضي.
class RsListTile extends StatelessWidget {
  const RsListTile({
    super.key,
    required this.title,
    this.titleSuffix = const <Widget>[],
    this.subtitle,
    this.subtitleWidget,
    this.titleWidget,
    this.titleStyle,
    this.subtitleStyle,
    this.subtitleColor,
    this.leadingIcon,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.onSecondaryTap,
    this.enabled = true,
    this.showChevron = false,
    this.isDestructive = false,
    this.padding,
    this.gap = Space.u16,
    this.minHeight = Sizes.rowMinHeight,
    this.maxHeight = double.infinity,
    this.backgroundColor,
  });

  final String title;

  /// حاجات بتترسم بعد العنوان على نفس السطر (أيقونة كتم، دبوس، شارة غير
  /// المقروء، وقت). بتترسم جوه الـExpanded بعد النص، زي ما الشاشة كانت
  /// بتعملها بنفسها.
  final List<Widget> titleSuffix;

  final String? subtitle;

  /// بديل [title] لما العنوان محتاج تنسيق جوه بعضه (تظليل الكلمة المطابقة
  /// في البحث). لو موجود بياخد مكان النص العادي.
  final Widget? titleWidget;

  /// بديل [subtitle] لما السطر محتاج تنسيق جوه بعضه (زي «مسودة:» بلون
  /// مختلف). لو موجود بياخد مكان النص العادي.
  final Widget? subtitleWidget;

  /// تجاوز ستايل العنوان/الشرح لما الشاشة عندها ستايل أخص.
  final TextStyle? titleStyle;
  final TextStyle? subtitleStyle;

  /// لون الشرح (مثلاً: غير المقروء بيلوّن الشرح بلون النص الأساسي).
  final Color? subtitleColor;

  /// أيقونة على الشمال (RTL: يمين) بترسم عريانة، من غير صندوق.
  final IconData? leadingIcon;

  /// بديل الأيقونة: أفاتار مثلاً.
  final Widget? leading;

  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// كليك يمين على الصف (ماوس/ويب) — بيفتح قائمة الصف عند مكان المؤشر،
  /// والضغطة المطولة على اللمس بتفضل زي ما هي (تحديد).
  /// البارامتر بياخد مكان المؤشر على الشاشة عشان القائمة تفتح عنده.
  final ValueChanged<Offset>? onSecondaryTap;

  final bool enabled;

  /// سهم في آخر الصف (بيتقلب مع اتجاه الكتابة).
  final bool showChevron;

  /// بند خطر: العنوان واللون بلون الخطأ.
  final bool isDestructive;

  final EdgeInsetsGeometry? padding;

  /// المسافة بين الأيقونة/الأفاتار والنص.
  final double gap;

  /// الارتفاع الأدنى والأقصى.
  ///
  /// الأدنى ٥٦، والسقف **مش** مفروض افتراضيًا: عنوان + شرح بخط Cairo
  /// بارتفاع 1.28 بيطلبوا ٤٩ جوه ٤٨ المتاحين في صف ٦٤، فالحد الأقصى كان
  /// بيقصّ ١px (اتمسك في test/ux_friction_test.dart). الصف بيكبر مع حجم
  /// خط المستخدم بدل ما يتقص، وصف المحادثة بيمرّر
  /// `minHeight: Sizes.listTileMinHeight` (٧٦).
  final double minHeight;
  final double maxHeight;

  /// خلفية الصف (وميض «وصلت رسالة» مثلاً). null = شفاف.
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    final palette = context.p;
    final typography = context.typography;
    final active = enabled && onTap != null;

    final titleColor = !enabled
        ? palette.textMuted
        : isDestructive
            ? palette.danger
            : palette.textPrimary;

    final Widget? leadingWidget = leading ??
        (leadingIcon == null
            ? null
            : SizedBox(
                width: Sizes.iconLg,
                height: Sizes.iconLg,
                child: Icon(
                  leadingIcon,
                  size: Sizes.iconMd,
                  color: isDestructive ? palette.danger : palette.textSecondary,
                ),
              ));

    return Semantics(
      button: active,
      enabled: enabled,
      child: Material(
        color: backgroundColor ?? Colors.transparent,
        // حلقة التركيز (ك-٧): إطار 1px بلون الأكسنت حوالين الصف لما ياخد
        // تركيز من الكيبورد. بترسم فوق المحتوى (foregroundDecoration)
        // عشان ما تحرّكش الصف ولا تغيّر ارتفاعه.
        child: _FocusRing(
          enabled: active,
          radius: context.radii.md,
          builder: (BuildContext context, FocusNode node) => InkWell(
          focusNode: node,
          onTap: active ? onTap : null,
          onLongPress: enabled ? onLongPress : null,
          onSecondaryTapUp: enabled && onSecondaryTap != null
              ? (TapUpDetails details) =>
                  onSecondaryTap!(details.globalPosition)
              : null,
          borderRadius: BorderRadius.circular(context.radii.md),
          splashFactory: InkSparkle.splashFactory,
          overlayColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
            if (states.contains(WidgetState.pressed)) {
              return palette.accent.withValues(alpha: Opacities.a08);
            }
            return null;
          }),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight, maxHeight: maxHeight),
            child: Padding(
              padding: padding ??
                  const EdgeInsetsDirectional.symmetric(
                    horizontal: Space.u16,
                    vertical: Space.u8,
                  ),
              child: Row(
                children: <Widget>[
                  if (leadingWidget != null) ...<Widget>[
                    leadingWidget,
                    SizedBox(width: gap),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: titleWidget ??
                                  Text(
                                    title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: (titleStyle ?? typography.listTitle)
                                        .copyWith(color: titleColor),
                                  ),
                            ),
                            ...titleSuffix,
                          ],
                        ),
                        if (subtitleWidget != null) ...<Widget>[
                          const SizedBox(height: Space.u2),
                          subtitleWidget!,
                        ] else if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                          const SizedBox(height: Space.u2),
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: (subtitleStyle ?? typography.subtitle)
                                .copyWith(
                              color: subtitleColor ?? palette.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing != null) ...<Widget>[
                    const SizedBox(width: Space.u12),
                    trailing!,
                  ],
                  if (showChevron) ...<Widget>[
                    const SizedBox(width: Space.u4),
                    const RsChevron(),
                  ],
                ],
              ),
            ),
          ),
        ),
        ),
      ),
    );
  }
}

/// حلقة التركيز على صف (ك-٧): إطار 1px بلون الأكسنت حوالين الصف بالكامل
/// لما ياخد تركيز من الكيبورد (Tab)، وبيروح أول ما التركيز يتنقل.
class _FocusRing extends StatefulWidget {
  const _FocusRing({
    required this.enabled,
    required this.radius,
    required this.builder,
  });

  final bool enabled;
  final double radius;
  final Widget Function(BuildContext context, FocusNode node) builder;

  @override
  State<_FocusRing> createState() => _FocusRingState();
}

class _FocusRingState extends State<_FocusRing> {
  final FocusNode _node = FocusNode(debugLabel: 'rs-list-tile');
  bool _focused = false;

  @override
  void initState() {
    super.initState();
    _node.addListener(_onFocus);
  }

  void _onFocus() {
    if (_focused == _node.hasFocus) return;
    if (!mounted) return;
    setState(() => _focused = _node.hasFocus);
  }

  @override
  void dispose() {
    _node.removeListener(_onFocus);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool ring = widget.enabled && _focused;
    return Container(
      foregroundDecoration: ring
          ? BoxDecoration(
              border: Border.all(
                color: context.p.accent,
                width: Sizes.borderWidth,
              ),
              borderRadius: BorderRadius.circular(widget.radius),
            )
          : null,
      child: widget.builder(context, _node),
    );
  }
}
