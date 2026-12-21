import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// سهم «‹» اللي في آخر صف الإعدادات — واحد في التطبيق كله.
///
/// ليه مرسوم ومش أيقونة جاهزة: أيقونة `Icons.chevron_right` من عيلة Material
/// خطها أرفع من أيقونات الصفوف (الخط واحد في كل الأيقونات، فالسهم الصغير
/// بيبان رفيع أوي جانب نص 16). الرسم هنا بيخلي السماكة [stroke] معروفة
/// ومضبوطة (1.75 = نفس وزن الأيقونات المجاورة)، والمقاس من [size].
///
/// الاتجاه بيتقلب لوحده في RTL، زي أي أيقونة سهم في Flutter.
class AppChevron extends StatelessWidget {
  const AppChevron({
    super.key,
    this.color,
    this.size = 18,
    this.stroke = 1.75,
    this.pointsToStart = false,
  });

  final Color? color;
  final double size;
  final double stroke;

  /// true = السهم بيشاور ناحية البداية (‹ في العربي)، زي سهم الرجوع.
  final bool pointsToStart;

  @override
  Widget build(BuildContext context) {
    final resolved = color ?? context.accents.metaRead;
    // في RTL «لقدّام» يعني ناحية الشمال. أيقونة Material كانت بتتقلب لوحدها
    // في RTL، فالرسم لازم يتقلب زيها وإلا السهم بيشاور للغلط.
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _ChevronPainter(
          color: resolved,
          stroke: stroke,
          pointsToStart: pointsToStart != rtl,
        ),
      ),
    );
  }
}

class _ChevronPainter extends CustomPainter {
  const _ChevronPainter({
    required this.color,
    required this.stroke,
    required this.pointsToStart,
  });

  final Color color;
  final double stroke;
  final bool pointsToStart;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final w = size.width;
    final h = size.height;
    // سهم في نص المربع: ٦٠٪ عرض و٥٨٪ ارتفاع، عشان ما يبانش مسنون.
    final dx = w * 0.34;
    final dy = h * 0.29;
    final cx = w / 2;
    final cy = h / 2;
    final forward = pointsToStart ? -1.0 : 1.0;

    final path = Path()
      ..moveTo(cx - dx * forward, cy - dy)
      ..lineTo(cx + dx * forward, cy)
      ..lineTo(cx - dx * forward, cy + dy);

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ChevronPainter old) =>
      old.color != color ||
      old.stroke != stroke ||
      old.pointsToStart != pointsToStart;
}
