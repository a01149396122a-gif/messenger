import 'package:flutter/material.dart';

import '../app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';

/// دخول فقاعة جديدة في المحادثة (جدول ٢ صف ٧ للصادر وصف ٩ للوارد).
///
/// الفقاعة الجديدة بس هي اللي بتتحرك: بتيجي من تحت شوية مع fade (الصادر
/// كمان بيتكبّر من 0.94 لـ1). الفقاعات القديمة مابيتحطلها أي ودجت خالص،
/// فمفيش أي تكلفة على القايمة وهي بتتمرير.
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

  @override
  void initState() {
    super.initState();
    // الرسالة القديمة مالهاش حركة، فمفيش داعي لأي مستمع.
    if (!_animated) {
      _controller.value = 1;
      return;
    }
    _curved = CurvedAnimation(
      parent: _controller,
      curve: activeMotion.emphasizedCurve,
    );
    _controller.addStatusListener(_onStatus);
    if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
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
    _curved?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // رسالة قديمة: من غير أي طبقة زيادة.
    if (!_animated) return widget.child;
    final curved = _curved!;
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final t = curved.value;
        final dy = (widget.outgoing ? Space.u16 : Space.u12) * (1 - t);
        final scale = widget.outgoing ? 0.94 + 0.06 * t : 1.0;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}
