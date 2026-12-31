import 'package:flutter/material.dart';

import 'fx_level.dart';

/// حد «حي» حوالين عنصر — بيتنفّس لما العنصر يكون نشط.
///
/// الاستخدام الوحيد المسموح: **كبسولة الكتابة وقت التركيز**. مش على
/// الفقاعات ولا الكروت — الحد المتحرك على عشرات العناصر في قايمة
/// بياكل الفريمات وبيلفت النظر لمكان غلط.
///
/// قواعد الأداء اللي بيمشي عليها:
/// - الرسم في `CustomPaint` جوّه [RepaintBoundary] عشان الأنيميشن
///   ما يعيدش رسم الشجرة اللي حواليه.
/// - مفيش `BackdropFilter` ولا `MaskFilter.blur` — الاتنين بيعملوا
///   `saveLayer` وبيتقلوا على أجهزة الموبايل المتوسطة.
/// - **الصمّام أولًا:** لو [Fx.enabled] بـfalse، الودجت بترسم حد ثابت
///   ومفيش controller شغّال خالص — مش حركة مخفية، ومش وميض.
class LivingBorder extends StatefulWidget {
  const LivingBorder({
    super.key,
    required this.child,
    required this.active,
    required this.color,
    this.radius = 24,
    this.width = 1.5,
  });

  final Widget child;

  /// العنصر في حالة تركيز؟ لما يبقى false الحد بيهدى (مفيش حركة).
  final bool active;

  final Color color;
  final double radius;
  final double width;

  @override
  State<LivingBorder> createState() => _LivingBorderState();
}

class _LivingBorderState extends State<LivingBorder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  );

  bool get _shouldRun => Fx.enabled && widget.active;

  @override
  void initState() {
    super.initState();
    Fx.level.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(LivingBorder old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    Fx.level.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  /// بيشغّل أو يوقف الـcontroller حسب الصمّام والحالة.
  ///
  /// لما الحركة تقف، بنرجّع القيمة لـ٠ عشان الحد يبقى ثابت مش متجمّد
  /// في نص الدورة.
  void _sync() {
    if (_shouldRun && Fx.continuous) {
      if (!_c.isAnimating) _c.repeat();
    } else if (_shouldRun) {
      if (!_c.isAnimating) _c.forward(from: 0);
    } else {
      if (_c.isAnimating) _c.stop();
      _c.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _c,
        builder: (BuildContext context, Widget? child) {
          return CustomPaint(
            foregroundPainter: _LivingBorderPainter(
              t: _c.value,
              color: widget.color,
              radius: widget.radius,
              width: widget.width,
              // الحركة بتحصل بس لما الصمّام يسمح؛ غير كده الحد ثابت
              // بشفافية كاملة.
              animated: _shouldRun,
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

class _LivingBorderPainter extends CustomPainter {
  _LivingBorderPainter({
    required this.t,
    required this.color,
    required this.radius,
    required this.width,
    required this.animated,
  });

  final double t;
  final Color color;
  final double radius;
  final double width;
  final bool animated;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rrect =
        RRect.fromRectAndRadius(rect.deflate(width / 2), Radius.circular(radius));

    if (!animated) {
      // الحركة مقفولة: حد زمردي واضح وساكن — مش باهت ومش مخفي.
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: 0.70),
      );
      return;
    }

    // تدرّج بيلف حوالين الحد. الشفافية بتتغيّر مع الدورة عشان يبان
    // «تنفّس» مش لون ثابت بيلف.
    final double sweep = t * 6.283185307179586;

    SweepGradient grad(double peak) => SweepGradient(
          startAngle: sweep,
          endAngle: sweep + 6.283185307179586,
          colors: <Color>[
            color.withValues(alpha: 0.18),
            color.withValues(alpha: peak),
            color.withValues(alpha: 0.18),
          ],
          stops: const <double>[0, 0.5, 1],
        );

    // هالة: نفس التدرّج بعرض أوسع وشفافية أقل. بتدي إحساس اللمعان من
    // غير `MaskFilter.blur` (اللي بيعمل saveLayer وممنوع في القوايم).
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.deflate(width * 1.5),
        Radius.circular(radius),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 4
        ..shader = grad(0.30).createShader(rect),
    );

    // الحد نفسه: قمة اللمعان ٨٠٪.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = grad(0.80).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LivingBorderPainter old) =>
      old.t != t || old.animated != animated || old.color != color;
}
