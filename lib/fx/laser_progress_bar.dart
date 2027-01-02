import 'package:flutter/material.dart';

import '../theme/tokens.dart';

import 'fx_level.dart';

/// شريط تقدّم بشعاع بيمشي عليه — **لشريط التسجيل الصوتي بس**.
///
/// مش بديل لشريط التقدّم العادي: الشريط العادي بيقول «فين أنا من
/// المدة»، وده بيقول «التسجيل شغّال دلوقتي» — عشان كده الحركة
/// بتشتغل بس وقت التسجيل الفعلي.
///
/// نفس قواعد [Fx]: الرسم في CustomPaint جوّه RepaintBoundary، مفيش
/// blur، ولو الصمّام مقفول الشريط بيرسم الحالة النهائية ساكنة.
class LaserProgressBar extends StatefulWidget {
  const LaserProgressBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 3,
    this.active = true,
  });

  /// من ٠ لـ١.
  final double value;
  final Color color;
  final double height;

  /// التسجيل شغّال؟ لو لأ، مفيش شعاع متحرك.
  final bool active;

  @override
  State<LaserProgressBar> createState() => _LaserProgressBarState();
}

class _LaserProgressBarState extends State<LaserProgressBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  bool get _shouldRun => Fx.enabled && widget.active;

  @override
  void initState() {
    super.initState();
    Fx.level.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(LaserProgressBar old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _sync();
  }

  @override
  void dispose() {
    Fx.level.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  void _sync() {
    if (_shouldRun) {
      if (!_c.isAnimating) _c.repeat(); // design-polish: ok (لمعان/تنفّس متكرر بطلب عبدالله — 0013/0014)
    } else {
      if (_c.isAnimating) _c.stop();
      _c.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        width: double.infinity,
        child: AnimatedBuilder(
          animation: _c,
          builder: (BuildContext context, _) => CustomPaint(
            painter: _LaserPainter(
              value: widget.value.clamp(0.0, 1.0),
              t: _c.value,
              color: widget.color,
              animated: _shouldRun,
            ),
          ),
        ),
      ),
    );
  }
}

class _LaserPainter extends CustomPainter {
  _LaserPainter({
    required this.value,
    required this.t,
    required this.color,
    required this.animated,
  });

  final double value;
  final double t;
  final Color color;
  final bool animated;

  @override
  void paint(Canvas canvas, Size size) {
    final double h = size.height;
    final RRect track = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, h),
      Radius.circular(h / 2),
    );
    canvas.drawRRect(
      track,
      Paint()..color = color.withValues(alpha: Opacities.a15),
    );

    if (value <= 0) return;
    final double w = size.width * value;
    final RRect filled = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, w, h),
      Radius.circular(h / 2),
    );
    canvas.drawRRect(filled, Paint()..color = color);

    if (!animated) return;
    // شعاع رفيع بيمشي على الجزء الممتلئ بس — مش على الشريط كله،
    // عشان ما يوعدش بحاجة لسه ماحصلتش.
    final double x = w * t;
    final Rect beam = Rect.fromLTWH(x - h, 0, h * 2.5, h);
    canvas.save();
    canvas.clipRRect(filled);
    canvas.drawRect(
      beam,
      Paint()
        ..shader = LinearGradient(
          colors: <Color>[
            color.withValues(alpha: 0),
            FxTokens.beam.withValues(alpha: Opacities.a75),
            color.withValues(alpha: 0),
          ],
        ).createShader(beam),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_LaserPainter old) =>
      old.value != value || old.t != t || old.animated != animated;
}
