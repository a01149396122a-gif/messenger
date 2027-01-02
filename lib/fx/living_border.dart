import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/tokens.dart';

/// تنعيم طور اللمعان: دالة رياضية بتحوّل تقدّم الطور لمنحنى ناعم.
/// مش منحنى حركة (مش بيتصفّر مع مفتاح قفل الحركة)، ومالوش توكن.
const Curve _phaseEase = Curves.easeInOut; // design-lint: ok (تنعيم طور اللمعان — دالة رياضية مش حركة)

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
    with TickerProviderStateMixin {
  // لف الضوء — ٢.٥ ثانية.
  late final AnimationController _rot = AnimationController(
    vsync: this,
    duration: kRotatePeriod,
  );

  // التنفّس — ساعة مستقلة تمامًا، عشان ما يتزامنش مع اللفة وميبقاش
  // فيه نطة سطوع لما اللفة تبدأ من الأول.
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: kBreathPeriod,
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
    _rot.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// بيشغّل أو يوقف الـcontroller حسب الصمّام والحالة.
  ///
  /// لما الحركة تقف، بنرجّع القيمة لـ٠ عشان الحد يبقى ثابت مش متجمّد
  /// في نص الدورة.
  void _sync() {
    if (_shouldRun && Fx.continuous) {
      if (!_rot.isAnimating) _rot.repeat(); // design-polish: ok (لمعان/تنفّس متكرر بطلب عبدالله — 0013/0014)
      if (!_breath.isAnimating) _breath.repeat(); // design-polish: ok (لمعان/تنفّس متكرر بطلب عبدالله — 0013/0014)
    } else if (_shouldRun) {
      if (!_rot.isAnimating) _rot.forward(from: 0);
      if (!_breath.isAnimating) _breath.forward(from: 0);
    } else {
      if (_rot.isAnimating) _rot.stop();
      if (_breath.isAnimating) _breath.stop();
      _rot.value = 0;
      _breath.value = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge(<Listenable>[_rot, _breath]),
        builder: (BuildContext context, Widget? child) {
          return CustomPaint(
            foregroundPainter: _LivingBorderPainter(
              t: _rot.value,
              b: _breath.value,
              color: widget.color,
              radius: widget.radius,
              width: widget.width,
              // الحركة بتحصل بس لما الصمّام يسمح؛ غير كده الحد ثابت
              // بشفافية كاملة.
              animated: _shouldRun,
              full: Fx.level.value == FxLevel.full,
            ),
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// لفة الضوء: ٢.٥ ثانية.
const Duration kRotatePeriod = Duration(milliseconds: 2500);

/// دورة التنفّس: ١.٦ ثانية.
///
/// **مش مضاعف للفة عن قصد** (٢.٥ ÷ ١.٦ = ١.٥٦٢٥). لو اتزامنوا، العين
/// بتلاقي نمط ثابت والحركة تبقى ميكانيكية. النسبة غير البسيطة دي هي
/// اللي بتدّي إحساس «حي».
const Duration kBreathPeriod = Duration(milliseconds: 1600);

/// شفافية الومضة عند لحظة [b] من **دورة التنفّس** (٠ لـ١).
///
/// `full` = ٠.٣٥ → ٠.٨٥ · `balanced` = ٠.٤٠ → ٠.٦٥.
/// دورية بالظبط في [b]: القيمة عند ٠ = عند ١، فمفيش نطة.
@visibleForTesting
double sparkAlpha(double b, {bool full = true}) {
  final double phase = 2 * math.pi * b;
  // easeInOut على موجة جيبية → صعود وهبوط ناعم مش خطي.
  final double s = _phaseEase.transform(0.5 - 0.5 * math.cos(phase));
  return full ? 0.35 + 0.50 * s : 0.40 + 0.25 * s;
}

/// طول الذيل (نسبة من المحيط) — بيطول لما اللمعان يقوى.
@visibleForTesting
double sparkTail(double b, {bool full = true}) {
  final double s =
      _phaseEase.transform(0.5 - 0.5 * math.cos(2 * math.pi * b));
  return full ? 0.10 + 0.16 * s : 0.06 + 0.08 * s;
}

class _LivingBorderPainter extends CustomPainter {
  _LivingBorderPainter({
    required this.t,
    required this.color,
    required this.radius,
    required this.width,
    required this.animated,
    required this.b,
    required this.full,
  });

  final double t;

  /// لحظة التنفّس (٠ لـ١) — ساعة مستقلة عن لفة [t].
  final double b;

  /// `full` = تنفّس أقوى وذيل أطول.
  final bool full;

  final Color color;
  final double radius;
  final double width;
  final bool animated;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    final RRect rrect = RRect.fromRectAndRadius(
        rect.deflate(width / 2), Radius.circular(radius));

    if (!animated) {
      // الحركة مقفولة: حد زمردي واضح وساكن — مش باهت ومش مخفي.
      canvas.drawRRect(
        rrect,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..color = color.withValues(alpha: Opacities.a70),
      );
      return;
    }

    // تدرّج بيلف حوالين الحد. الشفافية بتتغيّر مع الدورة عشان يبان
    // «تنفّس» مش لون ثابت بيلف.
    final double sweep = t * 6.283185307179586;

    // الحد الهادي تحت كل حاجة: الومضة بتمشي فوقه، والحد نفسه مايختفيش
    // في أي لحظة — لو اختفى، بيبان «ضوء بيلف» على فراغ مش حد حي.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..color = color.withValues(alpha: Opacities.a55),
    );

    final double peakA = sparkAlpha(b, full: full);
    final double tail = sparkTail(b, full: full);

    // ذيل المذنّب: بيصعد من الشفاف للقمة على طول [tail] وبعدين يقطع —
    // فالنور بيبان في مقدمة الذيل. طوله بيتغيّر مع التنفّس.
    SweepGradient grad(double a) => SweepGradient(
          startAngle: sweep,
          endAngle: sweep + 6.283185307179586,
          colors: <Color>[
            color.withValues(alpha: 0),
            color.withValues(alpha: 0),
            color.withValues(alpha: a),
            color.withValues(alpha: 0),
          ],
          stops: <double>[0, 0.86 - tail, 0.86, 0.87],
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
        ..shader = grad(peakA * 0.375).createShader(rect),
    );

    // الحد نفسه: قمة اللمعان ٨٠٪.
    canvas.drawRRect(
      rrect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..shader = grad(peakA).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_LivingBorderPainter old) =>
      old.t != t ||
      old.b != b ||
      old.full != full ||
      old.animated != animated ||
      old.color != color;
}
