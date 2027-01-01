import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// كارت: السطح الافتراضي لأي محتوى متجمّع (إعدادات، ملخص، بطاقة بروفايل).
///
/// استدارة 16، حد 1px، مسافة داخلية 16، وبياخد عنوان وتحت عنوان وبند إضافي.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    this.title,
    this.subtitle,
    this.child,
    this.trailing,
    this.onTap,
    this.padding,
    this.accent,
  });

  final String? title;
  final String? subtitle;

  /// البند الإضافي اللي تحت العنوان والشرح.
  final Widget? child;

  /// عنصر في آخر رأس الكارت (أيقونة أو زرار صغير).
  final Widget? trailing;

  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  /// لون حد مختلف (حالة خطأ أو تنبيه)؛ الافتراضي حد التوكنز.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    final radius = BorderRadiusDirectional.circular(Radii.r16);
    final hasHeader = title != null || subtitle != null || trailing != null;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (hasHeader)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    if (title != null)
                      Text(
                        title!,
                        style: typography.listTitle.copyWith(
                          color: tokens.textPrimary,
                        ),
                      ),
                    if (subtitle != null) ...<Widget>[
                      const SizedBox(height: Space.u2),
                      Text(
                        subtitle!,
                        style: typography.subtitle.copyWith(
                          color: tokens.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (trailing != null) ...<Widget>[
                const SizedBox(width: Space.u8),
                trailing!,
              ],
            ],
          ),
        if (child != null) ...<Widget>[
          if (hasHeader) const SizedBox(height: Space.u12),
          child!,
        ],
      ],
    );

    final card = Container(
      decoration: BoxDecoration(
        color: tokens.card,
        borderRadius: radius,
        border: Border.all(
          color: accent ?? tokens.border,
          width: Sizes.borderWidth,
        ),
        boxShadow: context.shadows.card,
      ),
      padding: padding ?? const EdgeInsets.all(Space.u16),
      child: body,
    );

    if (onTap == null) return card;

    return Material(
      color: tokens.card,
      shape: RoundedRectangleBorder(borderRadius: radius),
      child: InkWell(
        onTap: onTap,
        customBorder: RoundedRectangleBorder(borderRadius: radius),
        child: card,
      ),
    );
  }
}
