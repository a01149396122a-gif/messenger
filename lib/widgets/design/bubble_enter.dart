import 'package:flutter/material.dart';

import '../../design/app_design.dart' show activeMotion;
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
  });

  final bool fresh;
  final bool outgoing;
  final Widget child;

  /// تأخير بسيط لتدرّج أول دفعة رسايل لما المحادثة تفتح (صف ٥).
  final Duration delay;

  @override
  State<BubbleEnter> createState() => _BubbleEnterState();
}

class _BubbleEnterState extends State<BubbleEnter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: activeMotion.normal,
  );

  @override
  void initState() {
    super.initState();
    if (!widget.fresh) {
      _controller.value = 1;
    } else if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // رسالة قديمة: من غير أي طبقة زيادة.
    if (!widget.fresh) return widget.child;
    final motion = activeMotion;
    final curved = CurvedAnimation(
      parent: _controller,
      curve: motion.emphasizedCurve,
    );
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
