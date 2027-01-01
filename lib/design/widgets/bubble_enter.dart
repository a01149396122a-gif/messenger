import 'dart:async';

import 'package:flutter/material.dart';

import '../app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';

/// دخول فقاعة جديدة في المحادثة (جدول ٢ صف ٧ للصادر وصف ٩ للوارد).
///
/// الفقاعة الجديدة بس هي اللي بتتحرك: بتيجي من تحت شوية مع fade (الصادر
/// كمان بيتكبّر من 0.94 لـ1). الفقاعات القديمة مابيتحطلها أي ودجت خالص،
/// فمفيش أي تكلفة على القايمة وهي بتتمرير.
///
/// **التكلفة**: [FadeTransition] + [SlideTransition] + [ScaleTransition]
/// بيشتغلوا على الـRenderObject مباشرة، من غير `AnimatedBuilder` و`build()`
/// كل فريم ١٢٠Hz، ومن غير `Opacity` (اللي بيفتح `saveLayer` لكل فقاعة
/// بتدخل).
///
/// [fresh] بتتحسب لحظة وصول الرسالة (إرسال أو realtime)، ومش بتتغير بعد
/// كده، فالحركة بتحصل مرة واحدة.
class BubbleEnter extends StatefulWidget {
  const BubbleEnter({
    super.key,
    required this.fresh,
    required this.outgoing,
    required this.child,
    this.delay = Duration.zero,
    this.onEntered,
  });

  final bool fresh;
  final bool outgoing;
  final Widget child;

  /// تأخير بسيط لتدرّج أول دفعة رسايل لما المحادثة تفتح (صف ٥).
  final Duration delay;

  /// بيتنادى مرة واحدة لما حركة الدخول تخلص.
  ///
  /// الشات بيشيل الرسالة من قايمة «الجديدة» وقتها، بدل ما تفضل شايلها
  /// للأبد وكل إعادة بناء للفقاعة تفكّر إنها لسه بتدخل.
  final VoidCallback? onEntered;

  @override
  State<BubbleEnter> createState() => _BubbleEnterState();
}

class _BubbleEnterState extends State<BubbleEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: activeMotion.normal,
  );

  /// الفقاعة دي كانت «جديدة» أول ما اتبنت؟
  ///
  /// بيتقرأ مرة واحدة ومابيتغيّرش: لما الشات يشيل الرسالة من قايمة
  /// «الجديدة» بعد الحركة، الودجت مابتنزلش طبقات الرسم فجأة — نفس
  /// الـTransform والـOpacity بيفضلوا بقيمهم المحايدة، فالرسم ما بيتغيّرش.
  late final bool _animated = widget.fresh;

  /// منحنى الحركة بيتعمل **مرة واحدة** مع الـcontroller.
  ///
  /// قبل كده كان بيتعمل جوه `build()`، وكل `CurvedAnimation` بيسجّل مستمع
  /// على الـcontroller ومبيتشالش — فكل إعادة بناء للفقاعة كانت بتسيب مستمع
  /// زيادة على نفس الـcontroller للأبد.
  CurvedAnimation? _curved;

  /// مؤقّت التأخير. `Timer` مش `Future.delayed`: بيتلغي في [dispose]،
  /// فمفيش controller بيتحرّك لودجت اتشال من الشجرة.
  Timer? _delayTimer;

  Animation<double>? _scale;

  @override
  void initState() {
    super.initState();
    // الرسالة القديمة مالهاش حركة، فمفيش داعي لأي مستمع.
    if (!_animated) {
      _controller.value = 1;
      return;
    }
    final CurvedAnimation curved = CurvedAnimation(
      parent: _controller,
      curve: activeMotion.emphasizedCurve,
    );
    _curved = curved;
    if (widget.outgoing) {
      _scale = Tween<double>(begin: 0.94, end: 1).animate(curved);
    }
    _controller.addStatusListener(_onStatus);
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _controller.removeStatusListener(_onStatus);
    widget.onEntered?.call();
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _controller.removeStatusListener(_onStatus);
    _curved?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // رسالة قديمة: من غير أي طبقة زيادة.
    final Animation<double>? curved = _curved;
    if (!_animated || curved == null) return widget.child;

    Widget content = widget.child;
    final Animation<double>? scale = _scale;
    if (scale != null) {
      content = ScaleTransition(scale: scale, child: content);
    }
    return PixelSlideTransition(
      progress: curved,
      beginDy: widget.outgoing ? Space.u16 : Space.u12,
      child: FadeTransition(opacity: curved, child: content),
    );
  }
}

/// إزاحة رأسية **بالبكسل** مع تقدّم الحركة، من غير بناء الابن كل فريم.
///
/// `SlideTransition` بياخد الـOffset كنسبة من حجم الابن: 0.18 على فقاعة
/// ٨٠٠px = ١٤٤px، يعني الفقاعة الجديدة تطير من تحت الشاشة بدل ١٢–١٦px.
///
/// **المكسب الحقيقي**: `Transform.translate` واحد + صفر `build()` في كل
/// فريم (الابن جاي جاهز). **مش** «صفر layer»: `FadeTransition` بتدفع
/// `pushOpacity` زي `Opacity` بالظبط — نفس الـsaveLayer أثناء الحركة.
/// الفرق إنها بتشتغل على الـRenderObject مش بإعادة بناء الشجرة.
class PixelSlideTransition extends AnimatedWidget {
  const PixelSlideTransition({
    super.key,
    required Animation<double> progress,
    required this.beginDy,
    required this.child,
  }) : super(listenable: progress);

  /// المسافة الابتدائية بالبكسل (بتوصل صفر عند نهاية الحركة).
  final double beginDy;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final double t = (listenable as Animation<double>).value;
    return Transform.translate(offset: Offset(0, beginDy * (1 - t)), child: child);
  }
}
