import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// مجموعة بنود بعنوان صغير، وبين كل بند فاصل رفيع.
class ListSection extends StatelessWidget {
  const ListSection({
    super.key,
    this.title,
    required this.children,
    this.actionLabel,
    this.onAction,
    this.padding,
  });

  final String? title;
  final List<Widget> children;

  /// إجراء صغير جانب العنوان (زي «عرض الكل»).
  final String? actionLabel;
  final VoidCallback? onAction;

  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final tokens = context.colors;
    final typography = context.typography;

    return Padding(
      padding: padding ?? const EdgeInsets.symmetric(vertical: Space.u8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (title != null || actionLabel != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                start: Space.u16,
                end: Space.u8,
                bottom: Space.u4,
              ),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: title == null
                        ? const SizedBox.shrink()
                        : Text(
                            title!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: typography.sectionHeader.copyWith(
                              color: tokens.textSecondary,
                            ),
                          ),
                  ),
                  if (actionLabel != null && onAction != null)
                    TextButton(
                      onPressed: onAction,
                      child: Text(
                        actionLabel!,
                        style: typography.meta.copyWith(color: tokens.primary),
                      ),
                    ),
                ],
              ),
            ),
          for (var i = 0; i < children.length; i++) ...<Widget>[
            if (i > 0)
              Divider(
                height: Sizes.dividerThickness,
                thickness: Sizes.dividerThickness,
                color: tokens.border,
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}
