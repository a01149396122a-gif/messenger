import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import '../../core/haptics/app_haptics.dart';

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

  void _set(bool down) {
    // البوابة على الدخول بس. لو enabled اتقفل والصباع لسه على الزرار
    // (زرار بيتبدّل لحالة تحميل)، الحدث اللي بيرجّع الحالة لازم يعدي —
    // وإلا الزرار بيفضل مضغوط ومنوّر لحد اللمسة الجاية.
    if (down && !widget.enabled) return;
    if (_down == down) return;
    if (down) _buzz();
    setState(() => _down = down);
  }

  @override
  void didUpdateWidget(Pressable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.enabled && _down) {
      setState(() => _down = false);
    }
  }

  void _buzz() {
    switch (widget.haptic) {
      case PressHaptic.none:
        break;
      case PressHaptic.selection:
        AppHaptics.trigger(AppHaptic.selection);
      case PressHaptic.impact:
        AppHaptics.trigger(AppHaptic.medium);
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
          // الشجرة متتغيّرش شكلها أبداً هنا. `if (t == 0) return child!`
          // كانت بتحط طبقة إضافية أول ما الصباع تنزل، وده بيعيد بناء الابن
          // (وInkWell جواه) تحت الصباع: الـGestureRecognizer القديم بيتفصل
          // والضغطة بتتلغي، فالزرار بياخد ضغطتين على الجهاز وضغطة في التست
          // (لأن التست بيبعت النزول والرفع في نفس الفريم). الطبقة الشفافة
          // عند t=0 مش بترسم حاجة، فالسعر صفر.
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

    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? (widget.scale ?? motion.pressedScale) : 1,
        // النزول في pressIn (100ms) من لحظة اللمس، والرجوع في fast.
        duration: _down ? motion.pressIn : motion.fast,
        curve: motion.standardCurve,
        child: content,
      ),
    );
  }
}
