import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/design_tokens.dart';

/// استجابة الضغط الموحدة (جدول ٢ صف ٤٧).
///
/// للأزرار: scale من 1 لـpressedScale (0.97) في 120ms مع طبقة
/// `pressedOverlay` اللي المكوّن بيرسمها بنفسه. للصفوف: مفيش scale خالص —
/// الطبقة لوحدها، عشان القوايم الطويلة ما تهتزش وهي بتتسكرول.
///
/// الطبقة ليها مسارين:
///
/// - [borderRadius] متحدد: `DecoratedBox(position: foreground)` بنفس الشكل،
///   بلون شفافيته بتتحرك. مفيش color-filter layer خالص — ده المسار اللي
///   العناصر المتكررة (صفوف الإعدادات، الكروت، الأزرار) بتستخدمه، لأنه
///   بيفضل رخيص حتى لو الشاشة فيها عشرات العناصر دي.
/// - [borderRadius] مش متحدد: `ColorFiltered(BlendMode.srcATop)` فوق بكسلات
///   الابن المعتمة بس (fallback للعناصر اللي شكلها مش مستطيل مدوّر).
///
/// الاتنين بيرسموا نفس البكسلات على خلفية معتمة، فمفيش فرق بصري.
/// المدة من [AppMotion.fast].
///
/// الاستجابة بتبدأ لحظة ما الصباع تنزل (onPointerDown) مش بعد ما الحركة
/// تخلص: التصغير في [AppMotion.pressIn] (100ms)، والرجوع في
/// [AppMotion.fast] لما الصباع تترفع أو اللمسة تتلغي.
///
/// لما الحركة تتقفل، pressedScale بتبقى 1 ومدد الطبقة والضغط صفر، فالزرار
/// بيفضل ثابت ومفيش أي حركة.
///
/// والضغطة بتتلغي لو الحركة عدّت kTouchSlop (سكرول أو سحب)، فالعنصر اللي
/// جوه لستة بتتسكرول ما يفضلش مضغوط وهو بيتسكرول.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale,
    this.overlay = true,
    this.haptic = PressHaptic.none,
    this.borderRadius,
  });

  final Widget child;
  final bool enabled;

  /// نسبة التصغير عند الضغط. null = توكن pressedScale (0.97).
  final double? scale;

  /// طبقة `pressedOverlay` أثناء الضغط. الصفوف بتستخدم الطبقة لوحدها
  /// (`scale: 1`).
  final bool overlay;

  /// رد لمسي أول ما الصباع تنزل. الافتراضي مفيش: الاهتزاز للتبديلات
  /// (selection) والأحداث الكبيرة (impact) بس، مش لكل زرار.
  final PressHaptic haptic;

  /// نصف قطر شكل العنصر. لما يتحدد، طبقة الضغط بترسم `DecoratedBox`
  /// بنفس الشكل بدل `ColorFiltered` — نفس البكسلات من غير color-filter
  /// layer. سيبها null لو الشكل مش مستطيل مدوّر.
  ///
  /// [BorderRadiusGeometry] عشان تقبل الاتجاهية كمان (الصفوف بتستخدم
  /// `BorderRadiusDirectional`).
  final BorderRadiusGeometry? borderRadius;

  @override
  State<Pressable> createState() => _PressableState();
}

/// نوع الرد اللمسي عند الضغط.
enum PressHaptic {
  /// مفيش اهتزاز (الافتراضي).
  none,

  /// نقرة خفيفة: التبديلات والفلاتر.
  selection,

  /// نبضة أقوى: الأحداث الكبيرة بس (إنهاء مكالمة، حذف، إرسال).
  impact,
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  /// الصباع اللي بدأت الضغطة ومكانها لحظة النزول.
  ///
  /// Listener مش بيدخل الـgesture arena، فلو الضغطة بقت سكرول أو سحب
  /// (سحب الرد مثلًا) مفيش حاجة بتقوله. من غير الحاجز ده الشريحة أو
  /// الفقاعة بتفضل مضغوطة (مصغّرة ومصبّغة) طول السحب لحد ما الصباع
  /// تترفع. بنلغي الضغطة أول ما الحركة تعدّي kTouchSlop، والضغطة
  /// العادية (حركة أقل من الحاجز) زي ما هي.
  int? _pointer;
  Offset? _downAt;

  void _set(bool down) {
    if (!widget.enabled || _down == down) return;
    if (down) _buzz();
    setState(() => _down = down);
  }

  void _onDown(PointerDownEvent event) {
    if (_down) return;
    _pointer = event.pointer;
    _downAt = event.position;
    _set(true);
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer != _pointer) return;
    final Offset? at = _downAt;
    if (at == null) return;
    if ((event.position - at).distance > kTouchSlop) _release();
  }

  void _release() {
    _pointer = null;
    _downAt = null;
    _set(false);
  }

  void _buzz() {
    switch (widget.haptic) {
      case PressHaptic.none:
        break;
      case PressHaptic.selection:
        HapticFeedback.selectionClick();
      case PressHaptic.impact:
        HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;

    Widget content = widget.child;
    if (widget.overlay) {
      final overlayColor = context.colors.pressedOverlay;
      content = TweenAnimationBuilder<double>(
        tween: Tween<double>(end: _down ? 1 : 0),
        duration: motion.fast,
        curve: motion.standardCurve,
        builder: (BuildContext context, double t, Widget? child) {
          if (t == 0) return child!;
          final Color tint = overlayColor.withValues(alpha: overlayColor.a * t);
          final BorderRadiusGeometry? radius = widget.borderRadius;
          if (radius == null) {
            // Fallback: بيصبغ بكسلات الابن المعتمة بس.
            return ColorFiltered(
              colorFilter: ColorFilter.mode(tint, BlendMode.srcATop),
              child: child!,
            );
          }
          return DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(color: tint, borderRadius: radius),
            child: child!,
          );
        },
        child: content,
      );
    }

    final double pressedScale = widget.scale ?? motion.pressedScale;
    // scale: 1 معناها مفيش تصغير خالص (الفقاعات والصفوف): الطبقة لوحدها
    // هي الرد، ومفيش Transform حوالين العنصر — توفير حقيقي في لستة الشات
    // اللي فيها مئات الفقاعات.
    final Widget scaled = pressedScale == 1
        ? content
        : AnimatedScale(
            scale: _down ? pressedScale : 1,
            // النزول في pressIn (100ms) من لحظة اللمس، والرجوع في fast.
            duration: _down ? motion.pressIn : motion.fast,
            curve: motion.standardCurve,
            child: content,
          );

    return Listener(
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: (_) => _release(),
      onPointerCancel: (_) => _release(),
      child: scaled,
    );
  }
}
