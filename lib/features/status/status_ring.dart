import 'package:flutter/material.dart';

import '../../data/models/status.dart';
import '../../theme/app_theme.dart';
import '../chat/cached_media_image.dart';

/// صورة الحالة: دايرة بحرف الاسم، وحوالينها حلقة.
///
/// الحلقة بتقول إن فيه حالة مش متشافة ([hasUnseen]) — نفس فكرة واتساب:
/// حلقة سميكة بلون العلامة للمش متشاف، وشعرة رفيعة باهتة للمتشاف.
class StatusRing extends StatelessWidget {
  const StatusRing({
    super.key,
    required this.initial,
    required this.hasUnseen,
    this.seed = '',
    this.avatarUrl,
    this.size = 60,
  });

  final String initial;
  final bool hasUnseen;

  /// أساس لون الحالة اللي مالهاش صورة (الاسم أو الـ id) — نفس الأساس، نفس اللون.
  final String seed;

  /// صورة البروفايل: لينك (http) أو مسار جوه باكت الميديا. فاضية = الحروف.
  final String? avatarUrl;

  final double size;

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
                  color: Color(statusAvatarColorValue(seed)),
                ),
                child: _Avatar(
                  initial: initial,
                  seed: seed,
                  avatarUrl: avatarUrl,
                  texts: texts,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// الصورة لو موجودة، وإلا أول حرف على لون ثابت من الاسم.
class _Avatar extends StatelessWidget {
  const _Avatar({
    required this.initial,
    required this.seed,
    required this.avatarUrl,
    required this.texts,
  });

  final String initial;
  final String seed;
  final String? avatarUrl;
  final TextTheme texts;

  @override
  Widget build(BuildContext context) {
    final fallback = Center(
      child: Text(
        initial,
        style: texts.titleLarge?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final url = (avatarUrl ?? '').trim();
    if (url.isEmpty) return fallback;

    final Widget image;
    if (url.startsWith('http')) {
      image = Image.network(
        url,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => fallback,
      );
    } else {
      image = CachedMediaImage(
        path: url,
        fit: BoxFit.cover,
        errorWidget: fallback,
      );
    }
    return ClipOval(child: SizedBox.expand(child: image));
  }
}
