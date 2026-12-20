import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// صورة الحالة: دايرة بحرف الاسم، وحوالينها حلقة.
///
/// الحلقة بتقول إن فيه حالة مش متشافة ([hasUnseen]) — نفس فكرة واتساب:
/// حلقة سميكة بلون العلامة للمش متشاف، وشعرة رفيعة باهتة للمتشاف.
class StatusRing extends StatelessWidget {
  const StatusRing({
    super.key,
    required this.initial,
    required this.hasUnseen,
    this.size = 60,
    this.background,
  });

  final String initial;
  final bool hasUnseen;
  final double size;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final texts = context.texts;
    final scheme = context.colors;
    final ring = hasUnseen ? 3.0 : 1.5;
    final gap = hasUnseen ? 2.0 : 1.5;

    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: hasUnseen
              ? LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: <Color>[scheme.primary, scheme.primary.withValues(alpha: 0.55)],
                )
              : null,
          color: hasUnseen ? null : t.border,
        ),
        child: Padding(
          padding: EdgeInsets.all(ring),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: t.bg,
            ),
            child: Padding(
              padding: EdgeInsets.all(gap),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: background ?? t.surfaceSubtle,
                ),
                child: Center(
                  child: Text(
                    initial,
                    style: texts.titleLarge?.copyWith(
                      color: t.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
