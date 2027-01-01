import 'package:flutter/material.dart';

import '../app_design.dart' show activeMotion, motionLocked;

/// النقطة الحمرا أثناء التسجيل (جدول ٢ صف ١٨).
///
/// بتنوّر وتطفي بين 1 و0.35 طول ما التسجيل شغال، وبتقف على 1 لما الحركة
/// تتقفل أو لما التسجيل يخلص. الحركة بتتبني على [AnimationController] واحد
/// صغير، ومفيش أي حاجة بتتحرك وهي مش بتسجل.
class PulseDot extends StatefulWidget {
  const PulseDot({super.key, required this.child});

  final Widget child;

  @override
  State<PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: activeMotion.pulse,
  );

  /// منحنى النبض بيتعمل مرة واحدة ويتشال في [dispose].
  ///
  /// قبل كده كان بيتعمل جوه `build()`، وكل `CurvedAnimation` بيسجّل مستمع
  /// على الـcontroller ومبيتشالش — فكل rebuild كان بيزوّد مستمع دايم.
  CurvedAnimation? _curved;
  Animation<double>? _opacity;

  @override
  void initState() {
    super.initState();
    // نبض ذهاب وعودة: بيشتغل وقت التسجيل بس. بيقف لما الودجت تتشال (آخر
    // التسجيل) ولما مفتاح الحركة يتقفل — مش أنيميشن خلفية دايم.
    if (motionLocked) return;
    _controller.addStatusListener((status) {
      if (!mounted) return;
      if (status == AnimationStatus.completed) {
        _controller.reverse();
      } else if (status == AnimationStatus.dismissed) {
        _controller.forward();
      }
    });
    _controller.forward();
  }

  @override
  void dispose() {
    _curved?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (motionLocked) return widget.child;
    final curved = _curved ??= CurvedAnimation(
      parent: _controller,
      curve: activeMotion.standardCurve,
    );
    final opacity =
        _opacity ??= Tween<double>(begin: 1, end: 0.35).animate(curved);
    return FadeTransition(
      opacity: opacity,
      child: widget.child,
    );
  }
}
