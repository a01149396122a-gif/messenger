import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';

/// دخول متدرّج لعناصر قايمة عند أول فتح (٤٠ms بين العنصر والتالي).
///
/// أول [maxCount] عنصر بس بيتحركوا: القايمة الطويلة مش محتاجة تكلفة
/// أنيميشن لكل صف، واللي تحت بيظهر وهو بيتسكرول زي العادي.
///
/// بيتقفل تمامًا (مفيش ودجت زيادة ولا مؤقت) لما:
/// - الحركة مقفولة (`activeMotion.locked`)، أو
/// - النظام طالب تقليل الحركة ([MediaQuery.disableAnimationsOf]).
///
/// وبيتحسب مرة واحدة لكل عنصر: بعد أول ظهور العنصر مش بيرجع يتحرك مهما
/// حصل إعادة بناء للقايمة.
class StaggerIn extends StatefulWidget {
  const StaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.maxCount = 12,
  });

  /// ترتيب العنصر في القايمة.
  final int index;

  final Widget child;

  /// آخر عنصر بيشارك في التدرّج.
  final int maxCount;

  /// الخطوة بين عنصر والتالي: ٢ × [AppMotion.staggerStep] = ٤٠ms.
  static Duration stepOf(AppMotion motion) => motion.staggerStep * 2;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn> {
  bool _shown = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _schedule() {
    if (widget.index >= widget.maxCount) {
      _shown = true;
      return;
    }
    final AppMotion motion = activeMotion;
    if (motion.locked) {
      _shown = true;
      return;
    }
    _timer = Timer(StaggerIn.stepOf(motion) * widget.index, () {
      if (!mounted) return;
      setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppMotion motion = context.motion;
    // تقليل الحركة من النظام بيوقف التدرّج حتى لو مفتاح التطبيق مفتوح.
    if (motion.locked ||
        MediaQuery.maybeDisableAnimationsOf(context) == true ||
        widget.index >= widget.maxCount) {
      return widget.child;
    }
    return AnimatedSlide(
      offset: _shown ? Offset.zero : Offset(0, motion.staggerSlide),
      duration: motion.normal,
      curve: motion.enterCurve,
      child: AnimatedOpacity(
        opacity: _shown ? 1 : 0,
        duration: motion.normal,
        curve: motion.enterCurve,
        child: widget.child,
      ),
    );
  }
}
