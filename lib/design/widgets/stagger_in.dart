import 'dart:async';

import 'package:flutter/material.dart';

import '../app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';

/// دخول متدرّج لعناصر قايمة عند أول فتح (٤٠ms بين العنصر والتالي).
///
/// أول [maxCount] عنصر بس بيتحركوا: القايمة الطويلة مش محتاجة تكلفة
/// أنيميشن لكل صف، واللي تحت بيظهر وهو بيتسكرول زي العادي.
///
/// **التكلفة**: controller واحد لكل صف بيتحرك، و[FadeTransition] +
/// [SlideTransition] بيرسموا من غير استدعاء `build()` كل فريم — مش
/// `AnimatedSlide` + `AnimatedOpacity` (اتنين controllers و`setState` كل
/// فريم، وأغلفة بتفضل في الشجرة للأبد).
///
/// بيتقفل تمامًا (مفيش ودجت زيادة ولا مؤقت) لما:
/// - الحركة مقفولة (`activeMotion.locked`)، أو
/// - النظام طالب تقليل الحركة ([MediaQuery.disableAnimationsOf])، أو
/// - [enabled] بتبقى `false` (الصفوف جاية من الكاش: القايمة تفتح فورًا).
class StaggerIn extends StatefulWidget {
  const StaggerIn({
    super.key,
    required this.index,
    required this.child,
    this.maxCount = 12,
    this.enabled = true,
  });

  /// ترتيب العنصر في القايمة.
  final int index;

  final Widget child;

  /// آخر عنصر بيشارك في التدرّج.
  final int maxCount;

  /// `false` = الصف يظهر على طول من غير أي حركة.
  ///
  /// بيتحط `false` لما القايمة تترسم من الكاش: المستخدم مستني يشوف
  /// محادثاته، مش يشوفها بتتدرّج.
  final bool enabled;

  /// الخطوة بين عنصر والتالي: ٢ × [AppMotion.staggerStep] = ٤٠ms.
  static Duration stepOf(AppMotion motion) => motion.staggerStep * 2;

  @override
  State<StaggerIn> createState() => _StaggerInState();
}

class _StaggerInState extends State<StaggerIn>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  CurvedAnimation? _curved;
  Animation<Offset>? _slide;
  Timer? _timer;
  bool _animate = false;

  @override
  void initState() {
    super.initState();
    final AppMotion motion = activeMotion;
    _animate = widget.enabled &&
        !motion.locked &&
        widget.index < widget.maxCount;
    if (!_animate) return;

    final AnimationController controller = AnimationController(
      vsync: this,
      duration: motion.normal,
    );
    final CurvedAnimation curved = CurvedAnimation(
      parent: controller,
      curve: motion.enterCurve,
    );
    _controller = controller;
    _curved = curved;
    _slide = Tween<Offset>(
      begin: Offset(0, motion.staggerSlide),
      end: Offset.zero,
    ).animate(curved);

    final Duration delay = StaggerIn.stepOf(motion) * widget.index;
    if (delay == Duration.zero) {
      controller.forward();
    } else {
      _timer = Timer(delay, () {
        if (mounted) controller.forward();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _curved?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final Animation<double>? opacity = _curved;
    final Animation<Offset>? slide = _slide;
    // تقليل الحركة من النظام بيوقف التدرّج حتى لو مفتاح التطبيق مفتوح.
    if (!_animate ||
        opacity == null ||
        slide == null ||
        MediaQuery.maybeDisableAnimationsOf(context) == true) {
      return widget.child;
    }
    return SlideTransition(
      position: slide,
      child: FadeTransition(opacity: opacity, child: widget.child),
    );
  }
}
