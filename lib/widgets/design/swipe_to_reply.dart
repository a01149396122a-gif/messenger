import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../design/app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';

/// السحب على الرسالة للرد (جدول ٢ صف ٣٨).
///
/// الفقاعة بتتحرك مع الصباع لحد أقصى [maxDrag]، وأيقونة الرد بتكبر من 0.5
/// لـ1 مع السحب. لو المستخدم ساب بعد ما عدّى [threshold] بيتنفّذ الرد مع
/// رد فعل لمسي خفيف، ولو ساب قبلها الفقاعة بترتد مكانها في 200ms.
///
/// الحركة بتشتغل على الفقاعة اللي تحت الصباع بس — مش على القايمة كلها.
class SwipeToReply extends StatefulWidget {
  const SwipeToReply({
    super.key,
    required this.child,
    required this.onReply,
    this.enabled = true,
    this.threshold = Layout.swipeReplyThreshold,
  });

  final Widget child;
  final VoidCallback onReply;
  final bool enabled;

  /// بعد المسافة دي الرد بيتنفّذ لو المستخدم ساب.
  ///
  /// الافتراضي من التوكنز ([Layout.swipeReplyThreshold] = 64)؛ أي شاشة
  /// محتاجة حد مختلف تعدّي قيمتها هنا.
  final double threshold;

  /// أقصى مسافة سحب (u64 من المواصفة).
  static const double maxDrag = Space.u64;

  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply>
    with SingleTickerProviderStateMixin {
  static const double maxDrag = SwipeToReply.maxDrag;
  double get threshold => widget.threshold;

  late final AnimationController _return = AnimationController(
    vsync: this,
    duration: activeMotion.fast,
  );
  Animation<double>? _returnTween;

  double _dx = 0;
  bool _armed = false;

  @override
  void dispose() {
    _return.dispose();
    super.dispose();
  }

  void _onStart(DragStartDetails details) {
    _return.stop();
    setState(() {
      _dx = 0;
      _armed = false;
    });
  }

  void _onUpdate(DragUpdateDetails details) {
    final next = (_dx + details.delta.dx).clamp(-maxDrag, maxDrag);
    final armed = next.abs() >= threshold;
    // نقرة لمسية خفيفة أول ما يعدّي الحد، مش مع كل حركة.
    if (armed && !_armed) HapticFeedback.selectionClick();
    setState(() {
      _dx = next;
      _armed = armed;
    });
  }

  void _onEnd(DragEndDetails details) {
    final fire = _armed;
    if (fire) widget.onReply();
    _returnTween = Tween<double>(begin: _dx, end: 0).animate(
      CurvedAnimation(parent: _return, curve: activeMotion.exitCurve),
    );
    _return.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      setState(() {
        _dx = 0;
        _armed = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final animation = _returnTween;
    return GestureDetector(
      // الفقاعة نفسها هي مساحة اللمس: السحب بيتقري في كل عرضها.
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: widget.enabled ? _onStart : null,
      onHorizontalDragUpdate: widget.enabled ? _onUpdate : null,
      onHorizontalDragEnd: widget.enabled ? _onEnd : null,
      child: AnimatedBuilder(
        animation: _return,
        builder: (context, child) {
          final dx = animation != null && _return.isAnimating
              ? animation.value
              : _dx;
          final p = (dx.abs() / threshold).clamp(0.0, 1.0);
          return Stack(
            alignment: Alignment.center,
            children: <Widget>[
              if (p > 0)
                // الأيقونة على الناحية اللي الفقاعة بتسيبها وراها.
                Align(
                  alignment: dx > 0
                      ? Alignment.centerLeft
                      : Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: Space.u16,
                      end: Space.u16,
                    ),
                    child: Opacity(
                      opacity: p,
                      child: Transform.scale(
                        scale: 0.5 + 0.5 * p,
                        child: Icon(
                          Icons.reply_rounded,
                          size: Sizes.iconLg,
                          color: context.colors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(dx, 0),
                child: child,
              ),
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}
