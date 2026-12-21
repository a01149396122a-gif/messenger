import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// استجابة الضغط الموحدة (جدول ٢ صف ٤٧).
///
/// للأزرار: scale من 1 لـpressedScale (0.97) في 120ms مع طبقة
/// `pressedOverlay` اللي المكوّن بيرسمها بنفسه. للصفوف: مفيش scale خالص —
/// الطبقة لوحدها، عشان القوايم الطويلة ما تهتزش وهي بتتسكرول.
///
/// الطبقة بتترسم بـ`BlendMode.srcATop` فوق بكسلات الابن المعتمة بس، فشكل
/// العنصر (دايرة، كبسولة، مستطيل بحدود مدوّرة) بيفضل زي ما هو من غير ما
/// المكوّن يعرف نصف القطر. المدة من [AppMotion.fast].
///
/// لما الحركة تتقفل، pressedScale بتبقى 1 ومدد الطبقة صفر، فالزرار بيفضل
/// ثابت ومفيش أي حركة.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale,
    this.overlay = true,
  });

  final Widget child;
  final bool enabled;

  /// نسبة التصغير عند الضغط. null = توكن pressedScale (0.97).
  final double? scale;

  /// طبقة `pressedOverlay` أثناء الضغط. الصفوف بتستخدم الطبقة لوحدها
  /// (`scale: 1`).
  final bool overlay;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool down) {
    if (!widget.enabled || _down == down) return;
    setState(() => _down = down);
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
          return ColorFiltered(
            colorFilter: ColorFilter.mode(
              overlayColor.withValues(alpha: overlayColor.a * t),
              BlendMode.srcATop,
            ),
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
        duration: motion.fast,
        curve: motion.standardCurve,
        child: content,
      ),
    );
  }
}
