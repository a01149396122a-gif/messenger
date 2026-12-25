import 'package:flutter/material.dart';

import '../app_design.dart' show activeMotion;
import '../../theme/design_tokens.dart';
import '../../core/haptics/app_haptics.dart';

/// السحب على الرسالة للرد (جدول ٢ صف ٣٨).
///
/// الفقاعة بتتحرك مع الصباع لحد أقصى [maxDrag]، وأيقونة الرد بتكبر من 0.5
/// لـ1 مع السحب. بعد [threshold] الحركة بتقاوم: المسافة الزيادة بتتحسب
/// بـ35% بس (rubber-band) بدل ما الفقاعة تقف فجأة على حد ناشف. لو المستخدم
/// ساب بعد العتبة بيتنفّذ الرد مع رد فعل لمسي خفيف، ولو ساب قبلها الفقاعة
/// بترتد مكانها في 200ms.
///
/// الاتجاهين زي واتساب: السحب يمين أو شمال بيسلّح الرد، والفقاعة بتتحرك
/// ناحية الصباع وأيقونة الرد بتطلع على الناحية اللي الفقاعة سايباها وراها.
/// (قبل كده كان اتجاه واحد بس — ناحية نهاية السطر — والاتجاه التاني
/// مالهوش رد خالص، فالسحب «مش شغال» في نص الحالات.)
///
/// الحركة بتشتغل على الفقاعة اللي تحت الصباع بس — مش على القايمة كلها.
/// عشان كده الإزاحة في [ValueNotifier] مش في `setState`: كل حركة صباع
/// بتعيد رسم الطبقة اللي بتتحرك بس، مش الشات كله.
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

  /// بعد المسافة دي الرد بيتنفّذ لو المستخدم ساب، ومنها بتبدأ مقاومة
  /// الـrubber-band.
  ///
  /// الافتراضي من التوكنز ([Layout.swipeReplyThreshold] = 64)؛ أي شاشة
  /// محتاجة حد مختلف تعدّي قيمتها هنا.
  final double threshold;

  /// أقصى مسافة سحب. أعلى من العتبة عشان الـrubber-band يبان:
  /// من [Layout.swipeReplyThreshold] لـ[Layout.swipeReplyMaxDrag]
  /// الفقاعة بتتحرك بـ35% من مسافة الصباع.
  static const double maxDrag = Layout.swipeReplyMaxDrag;

  /// نسبة الحركة اللي بتفضل بعد العتبة: 0.35 = الصباع بيمشي متر والفقاعة
  /// بتمشي 35 سنتي.
  static const double resistance = 0.35;

  /// تكبير أيقونة الرد لما الرد يبقى مسلّح (عدّى العتبة).
  static const double armedScale = 1.12;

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

  /// إزاحة السحب الحالية. البناء بيسمع عليها لوحدها.
  final ValueNotifier<double> _dragDx = ValueNotifier<double>(0);

  /// الرد مسلّح: عدّى العتبة. بيتغيّر مع [_dragDx] فمش محتاج notifier تاني.
  bool _armed = false;

  @override
  void dispose() {
    _dragDx.dispose();
    _return.dispose();
    super.dispose();
  }

  /// مقاومة بعد العتبة، وسقفها [maxDrag] زي الأول.
  ///
  /// لو العتبة = السقف (الافتراضي) الناتج نفسه بالظبط زي الـclamp القديم؛
  /// الفرق بيبان لما شاشة تعدّي عتبة أصغر من السقف.
  double _rubber(double raw) {
    final double abs = raw.abs();
    final double stretched = abs <= threshold
        ? abs
        : threshold + (abs - threshold) * SwipeToReply.resistance;
    final double capped = stretched > maxDrag ? maxDrag : stretched;
    return raw.isNegative ? -capped : capped;
  }

  /// اتجاه السحب الحالي: +1 يمين، -1 شمال، 0 لسه ما بدأش.
  ///
  /// واتساب بيسلّح الرد في الاتجاهين، فاللي بيتحدد بالاتجاه هو ناحية حركة
  /// الفقاعة وأيقونة الرد بس — مش تنفيذ الرد.
  double _dragSign = 0;

  void _onStart(DragStartDetails details) {
    _return.stop();
    _dragDx.value = 0;
    _armed = false;
    _dragSign = 0;
  }

  void _onUpdate(DragUpdateDetails details) {
    final double dx = details.delta.dx;
    if (dx == 0) return;
    final double sign = dx.isNegative ? -1 : 1;
    // المستخدم عكس اتجاهه في نص السحب: بنبدأ من الصفر في الاتجاه الجديد
    // بدل ما نجمع حركتين متعاكستين (كانت بتخلي الفقاعة تقف مكانها).
    if (_dragSign != 0 && sign != _dragSign) {
      _dragSign = sign;
      if (_dragDx.value != 0 || _armed) {
        _dragDx.value = 0;
        _armed = false;
      }
      return;
    }
    _dragSign = sign;
    final double next = _rubber(_dragDx.value.abs() + dx.abs());
    final bool armed = next >= threshold;
    // نقرة لمسية خفيفة أول ما يعدّي الحد، مش مع كل حركة.
    if (armed && !_armed) AppHaptics.trigger(AppHaptic.selection);
    _armed = armed;
    _dragDx.value = next * sign;
  }

  void _onEnd(DragEndDetails details) {
    final bool fire = _armed;
    if (fire) widget.onReply();
    _returnTween = Tween<double>(begin: _dragDx.value, end: 0).animate(
      CurvedAnimation(parent: _return, curve: activeMotion.exitCurve),
    );
    _return.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      _armed = false;
      _dragDx.value = 0;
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
        animation: Listenable.merge(<Listenable?>[_return, _dragDx]),
        builder: (context, child) {
          final double dx = animation != null && _return.isAnimating
              ? animation.value
              : _dragDx.value;
          final double p = (dx.abs() / threshold).clamp(0.0, 1.0);
          // مسلّح = عدّى العتبة، وأثناء الرجوع الأيقونة بتنزل مع الحركة.
          final bool armed = _armed && dx.abs() >= threshold;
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
                        scale: armed ? SwipeToReply.armedScale : 0.5 + 0.5 * p,
                        child: Stack(
                          alignment: Alignment.center,
                          children: <Widget>[
                            // دايرة خفيفة ورا الأيقونة لما الرد يبقى مسلّح:
                            // إشارة إن الليلة دي هتنفّذ لو ساب.
                            if (armed)
                              SizedBox.square(
                                dimension: Sizes.touchTargetMin,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: context.colors.pressedOverlay,
                                  ),
                                ),
                              ),
                            Icon(
                              Icons.reply_rounded,
                              size: Sizes.iconLg,
                              color: context.colors.textSecondary,
                            ),
                          ],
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
