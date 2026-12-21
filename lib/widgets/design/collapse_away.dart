import 'package:flutter/material.dart';

import '../../design/app_design.dart' show activeMotion;

/// طيّ عنصر خارج القايمة (جدول ٢ صف ٤٤).
///
/// الرسالة المحذوفة كانت بتختفي من القايمة في نفس الفريم، فالصفوف اللي
/// تحتها بتنط لفوق. الودجت دي بتخلّي العنصر يتلاشى (opacity) وبعدين يلمّ
/// ارتفاعه (sizeFactor) في 200ms، وبعدها الأب بيشيله.
///
/// بتتحط على العنصر اللي بيتشال بس، مش على كل عنصر في القايمة: التكلفة
/// وقت الحذف، مش وقت التمرير.
class CollapseAway extends StatefulWidget {
  const CollapseAway({super.key, required this.child});

  final Widget child;

  @override
  State<CollapseAway> createState() => _CollapseAwayState();
}

class _CollapseAwayState extends State<CollapseAway>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: activeMotion.normal,
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = 1 - _controller.value;
        return ClipRect(
          child: Align(
            alignment: AlignmentDirectional.topStart,
            heightFactor: t,
            child: Opacity(opacity: t, child: child),
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// بيطوي العنصر لو [collapsing]، وإلا بيرجّعه زي ما هو من غير أي ودجت زيادة.
class MaybeCollapseAway extends StatelessWidget {
  const MaybeCollapseAway({
    super.key,
    required this.collapsing,
    required this.child,
  });

  final bool collapsing;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      collapsing ? CollapseAway(child: child) : child;
}
