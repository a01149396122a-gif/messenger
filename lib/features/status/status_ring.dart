import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../chat/cached_media_image.dart';
import '../../theme/status_tokens.dart';
import '../../theme/tokens.dart';
import '../../theme/app_theme.dart';

/// شكل حلقة الحالة.
enum StatusRingStyle {
  /// فيها حالات مش متشافة: قوس/أقواس بلون العلامة.
  unseen,

  /// كلها اتشافت: حلقة رفيعة رمادية.
  seen,

  /// صاحبها مكتوم عندي: حلقة متقطعة رمادية.
  muted,
}

/// حلقة الحالة + الأفاتار جواها.
///
/// المقاسات ثابتة في كل الحالات (64 صندوق خارجي / 54 أفاتار داخلي) عشان
/// الشريط ما يهزش لما حالة تتشاف. الرسم بـ CustomPainter مش بودجات متداخلة.
class StatusRing extends StatelessWidget {
  const StatusRing({
    super.key,
    required this.initial,
    required this.seed,
    required this.style,
    this.avatarUrl,
    this.avatarImage,
    this.avatar,
    this.size = StatusRingTokens.size,
    this.segmentCount = 1,
  });

  final String initial;

  /// أساس لون الأفاتار لما مفيش صورة (الاسم أو الـ id).
  final String seed;

  final StatusRingStyle style;

  /// صورة البروفايل: لينك http أو مسار جوه باكت الميديا.
  final String? avatarUrl;

  /// صورة جاهزة (للاختبارات واللقطات) — بتغلب [avatarUrl].
  final ImageProvider? avatarImage;

  /// محتوى الأفاتار من بره (مثلاً `UserAvatar` بتاع التطبيق).
  ///
  /// ليه؟ لأن مسار صورة البروفايل بيتحل عن طريق `AvatarStore`/`MediaCache`
  /// مع الافتراضي الرمادي — لو الحلقة رسمت المسار بنفسها، أي مسار لسه
  /// ما اتحلّش بيسيب دايرة فاضية جوّه الحلقة.
  final Widget? avatar;

  /// قطر الأفاتار جوّه حلقة بقطر [ringSize].
  ///
  /// النسبة من المرجع: الأفاتار بيسيب [StatusRingTokens.ringWidth] للحلقة
  /// وحواليه فراغ [StatusRingTokens.ringGap]، فالنسبة ثابتة مهما كان المقاس.
  static double avatarDiameter(double ringSize) =>
      ringSize - 2 * (StatusRingTokens.ringWidth + StatusRingTokens.ringGap);

  /// القطر الخارجي للحلقة.
  final double size;

  /// عدد الحالات (بيتحول لأقواس في وضع «مش متشاف»).
  final int segmentCount;

  double get _avatarSize => avatarDiameter(size);

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _RingPainter(
                style: style,
                segments: segmentCount,
                brand: t.brandPrimary,
                seen: t.ringSeen,
              ),
            ),
          ),
          SizedBox(
            width: _avatarSize,
            height: _avatarSize,
            child: ClipOval(
              child: DecoratedBox(
                // قاعدة صاحب المشروع: مفيش ألوان مشتقة من الاسم ولا حروف.
                // أي دايرة بلا صورة = دايرة رمادية + أيقونة شخص رمادية.
                decoration: BoxDecoration(
                  color: t.surfaceSubtle,
                  shape: BoxShape.circle,
                ),
                child: avatar ??
                    _AvatarContent(
                      initial: initial,
                      avatarUrl: avatarUrl,
                      avatarImage: avatarImage,
                      letterSize: size * (20 / 64),
                    ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AvatarContent extends StatelessWidget {
  const _AvatarContent({
    required this.initial,
    required this.avatarUrl,
    required this.avatarImage,
    required this.letterSize,
  });

  final String initial;
  final String? avatarUrl;
  final ImageProvider? avatarImage;
  final double letterSize;

  @override
  Widget build(BuildContext context) {
    // زي واتساب: أيقونة شخص رمادية، مفيش حروف.
    final fallback = Center(
      child: Icon(
        Icons.person,
        size: letterSize * 1.4,
        color: context.colors.textSecondary,
      ),
    );

    final ready = avatarImage;
    if (ready != null) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          fallback,
          Image(image: ready, fit: BoxFit.cover),
        ],
      );
    }

    final url = (avatarUrl ?? '').trim();
    if (url.isEmpty) return fallback;

    // الصورة بتترسم في دايرة صغيرة: بنبعت مقاسها للفك بدل ما تتفك
    // بأبعادها الأصلية وتاخد ذاكرة على الفاضي.
    //
    // الافتراضي تحت الصورة في كل الحالات: الصورة اللي لسه بتتحمل أو
    // مسار مش متحلّل كان بيسيب دايرة فاضية جوّه الحلقة (الشريط كان بيبان
    // من غير صور خالص)، والافتراضي بيضمن إن فيه حاجة ظاهرة من أول إطار.
    return SizedBox.expand(
      child: LayoutBuilder(
        builder: (context, ring) {
          final w = ring.maxWidth.isFinite ? ring.maxWidth : null;
          final h = ring.maxHeight.isFinite ? ring.maxHeight : null;
          final Widget picture;
          if (url.startsWith('http')) {
            picture = Image.network(
              url,
              width: w,
              height: h,
              // لينك جديد كل مرة = إطار فاضي مكان الصورة لحظة التبديل.
              gaplessPlayback: true,
              cacheWidth: decodeCachePixels(context, w),
              cacheHeight: decodeCachePixels(context, h),
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => const SizedBox.shrink(),
            );
          } else {
            picture = CachedMediaImage(
              path: url,
              width: w,
              height: h,
              fit: BoxFit.cover,
              errorWidget: const SizedBox.shrink(),
            );
          }
          return Stack(
            fit: StackFit.expand,
            children: <Widget>[fallback, picture],
          );
        },
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.style,
    required this.segments,
    required this.brand,
    required this.seen,
  });

  final StatusRingStyle style;
  final int segments;
  final Color brand;
  final Color seen;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // سُمك الحلقة من التوكنز: ٢٫٥ للحالة اللي فيها جديد، وأرفع بحد (1)
    // للحلقة المتشافة عشان «اتشافت» تبان أهدى.
    final stroke = style == StatusRingStyle.unseen
        ? Sizes.storyRingWidth
        : Sizes.storyRingWidth - Sizes.borderWidth;
    final radius = (size.width - stroke) / 2;
    final rect = Rect.fromCircle(center: center, radius: radius);

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = style == StatusRingStyle.unseen ? brand : seen;

    switch (style) {
      case StatusRingStyle.seen:
        canvas.drawCircle(center, radius, paint);
        break;
      case StatusRingStyle.muted:
        _paintDashed(canvas, rect, paint, dash: Space.u4, gap: Space.u3);
        break;
      case StatusRingStyle.unseen:
        final count = segments.clamp(1, 8);
        if (count == 1) {
          canvas.drawCircle(center, radius, paint);
        } else {
          // قوس لكل حالة بزاوية فراغ 6° — الشكل بيقول «فيه كام حالة».
          const gapDeg = 6.0;
          final sweep = (360 - gapDeg * count) / count;
          var start = -90.0;
          for (var i = 0; i < count; i++) {
            canvas.drawArc(
              rect,
              start * math.pi / 180,
              sweep * math.pi / 180,
              false,
              paint,
            );
            start += sweep + gapDeg;
          }
        }
        break;
    }
  }

  void _paintDashed(Canvas canvas, Rect rect, Paint paint,
      {required double dash, required double gap}) {
    final circumference = 2 * math.pi * rect.width / 2;
    final step = dash + gap;
    var drawn = 0.0;
    while (drawn < circumference) {
      final startAngle = (drawn / circumference) * 2 * math.pi - math.pi / 2;
      final sweepAngle = (dash / circumference) * 2 * math.pi;
      canvas.drawArc(rect, startAngle, sweepAngle, false, paint);
      drawn += step;
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) =>
      old.style != style ||
      old.segments != segments ||
      old.brand != brand ||
      old.seen != seen;
}
