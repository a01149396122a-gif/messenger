import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// صف مسطّح زي صفوف واتساب: أيقونة، عنوان، سطر شرح، وحاجة على الطرف.
///
/// مش `ListTile`: ده بيفرض لون خلفية للأيقونة وحد أدنى ٤٨ وحشوة جاهزة،
/// واحنا عايزين أيقونة عريانة على الخلفية (مفيش دايرة رمادية)، وارتفاع
/// بين [Sizes.rowMinHeight] و[Sizes.rowMaxHeight]، وموجة ضغط من
/// [AppPalette.accent] بغطاء خفيف بدل الرمادي الافتراضي.
class RsListTile extends StatelessWidget {
  const RsListTile({
    super.key,
    required this.title,
    this.subtitle,
    this.leadingIcon,
    this.leading,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.enabled = true,
    this.showChevron = false,
    this.isDestructive = false,
    this.padding,
  });

  final String title;
  final String? subtitle;

  /// أيقونة على الشمال (RTL: يمين) بترسم عريانة، من غير صندوق.
  final IconData? leadingIcon;

  /// بديل الأيقونة: أفاتار مثلاً.
  final Widget? leading;

  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool enabled;

  /// سهم في آخر الصف (بيتقلب مع اتجاه الكتابة).
  final bool showChevron;

  /// بند خطر: العنوان واللون بلون الخطأ.
  final bool isDestructive;

  final EdgeInsetsGeometry? padding;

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
      child: InkWell(
        onTap: active ? onTap : null,
        onLongPress: enabled ? onLongPress : null,
        borderRadius: BorderRadius.circular(context.radii.md),
        splashFactory: InkSparkle.splashFactory,
        overlayColor: WidgetStateProperty.resolveWith((Set<WidgetState> states) {
          if (states.contains(WidgetState.pressed)) {
            return palette.accent.withValues(alpha: Opacities.a08);
          }
          return null;
        }),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: Sizes.rowMinHeight,
            maxHeight: Sizes.rowMaxHeight,
          ),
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
                  const SizedBox(width: Space.u16),
                ],
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: typography.listTitle.copyWith(color: titleColor),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.u2),
                        Text(
                          subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: typography.subtitle
                              .copyWith(color: palette.textSecondary),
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
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    size: Sizes.iconMd,
                    color: palette.textMuted,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
