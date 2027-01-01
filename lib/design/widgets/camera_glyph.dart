import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// أيقونة الكاميرا زي واتساب: **مصمتة مش خط**.
///
/// و-٢ في `wa-design-system`: أيقونة واتساب اسمها `ic-photo-camera-filled`،
/// مقاسها ٢٤×٢٤، وشكلها جسم مستطيل بزوايا دايرة + عدسة دايرة جوه النص +
/// حلقة داخلية + نتوء صغير فوق. أيقونة Material (`photo_camera_outlined`)
/// خط رفيع من غير النتوء، فكانت باينة مختلفة عن واتساب في الكومبوزر وفي
/// ورقة المرفقات.
///
/// الرسم بيتعمل هنا بـ[Path] بدل ما نجيب أصل من APK واتساب (المصدر مقفول)،
/// والنِّسَب كلها على مربّع ٢٤ وأي مقاس بيتحجّم عليه.
class CameraGlyph extends StatelessWidget {
  const CameraGlyph({
    super.key,
    this.size = Sizes.iconLg,
    this.color,
  });

  /// المقاس النهائي — الافتراضي ٢٤ زي الـAPK.
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _CameraGlyphPainter(
          color: color ?? IconTheme.of(context).color ?? context.colors.textPrimary,
        ),
        // الرسم كله على مربّع ٢٤، فالـsize بيتحجّم عليه في الـpainter.
        isComplex: false,
      ),
    );
  }
}

class _CameraGlyphPainter extends CustomPainter {
  const _CameraGlyphPainter({required this.color});

  final Color color;

  /// المساحة المرجعية اللي النِّسَب مكتوبة عليها.
  static const double _design = 24;

  @override
  void paint(Canvas canvas, Size size) {
    final double s = size.shortestSide / _design;
    canvas.save();
    canvas.scale(s);
    final Paint fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // الجسم: مستطيل بزوايا دايرة.
    final Path body = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(1.6, 7.0, 20.8, 14.4),
          const Radius.circular(3.6),
        ),
      );
    // النتوء اللي فوق (بيت القفل/الفلاش) — ده اللي بيميّز شكل واتساب.
    final Path bump = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(8.4, 4.0, 6.4, 4.4),
          const Radius.circular(1.6),
        ),
      );
    // العدسة: فتحة في الجسم + نقطة جوه.
    final Path lens = Path()
      ..addOval(Rect.fromCircle(center: const Offset(12, 14.4), radius: 5.2));

    final Path shape = Path.combine(
      PathOperation.difference,
      Path.combine(PathOperation.union, body, bump),
      lens,
    );
    canvas.drawPath(shape, fill);
    canvas.drawCircle(const Offset(12, 14.4), 2.5, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CameraGlyphPainter oldDelegate) =>
      oldDelegate.color != color;
}
