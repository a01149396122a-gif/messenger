import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// حرف «G» بتاع جوجل بألوانه الرسمية الأربعة.
///
/// كان الزر بيستخدم `Icons.account_circle_outlined` — أيقونة شخص عامة مالهاش
/// علاقة بجوجل، فالمستخدم مكانش بيعرف إن الزرار ده دخول بجوجل من الأيقونة.
/// ده رسم للشكل نفسه (مش صورة) عشان يبان حاد على أي مقاس، ويشتغل على الويب
/// والأندرويد من غير ملفات assets ولا حزمة svg.
class GoogleGIcon extends StatelessWidget {
  const GoogleGIcon({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _GoogleGPainter(),
        // القارئ الصوتي بيسمع اسم الزرار من الليبل، والأيقونة نفسها زينة.
        isComplex: false,
      ),
    );
  }
}

class _GoogleGPainter extends CustomPainter {
  // ألوان جوجل الرسمية في الهوية البصرية.
  static const Color _blue = Color(0xFF4285F4);
  static const Color _red = Color(0xFFEA4335);
  static const Color _yellow = Color(0xFFFBBC05);
  static const Color _green = Color(0xFF34A853);

  @override
  void paint(Canvas canvas, Size size) {
    final double outer = math.min(size.width, size.height) / 2;
    final double stroke = outer * 0.40;
    final double radius = outer - stroke / 2;
    final Offset center = Offset(size.width / 2, size.height / 2);
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt
      ..isAntiAlias = true;

    // الزوايا بالدرجات: 0 = يمين، والزيادة في اتجاه عقارب الساعة.
    void arc(Color color, double startDeg, double sweepDeg) {
      canvas.drawArc(
        rect,
        startDeg * math.pi / 180,
        sweepDeg * math.pi / 180,
        false,
        paint..color = color,
      );
    }

    // الترتيب زي الشعار: أحمر فوق شمال، أصفر تحت شمال، أخضر تحت يمين،
    // أزرق فوق يمين — والأزرق بيكمّل في الشرطة الأفقية بتاعة الـG.
    arc(_red, 180, 105);
    arc(_yellow, 105, 75);
    arc(_green, 35, 70);
    arc(_blue, 300, 60);

    // الشرطة الأفقية: من نص الدايرة لليمين، بنفس سُمك الحرف.
    final Paint bar = Paint()
      ..color = _blue
      ..isAntiAlias = true;
    canvas.drawRect(
      Rect.fromLTRB(
        center.dx,
        center.dy - stroke / 2,
        center.dx + radius + stroke / 2,
        center.dy + stroke / 2,
      ),
      bar,
    );
  }

  @override
  bool shouldRepaint(covariant _GoogleGPainter oldDelegate) => false;
}
