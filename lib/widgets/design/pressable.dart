import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// استجابة الضغط الموحدة (جدول ٢ صف ٤٧).
///
/// للأزرار: scale من 1 لـpressedScale (0.97) في 120ms مع الـoverlay اللي
/// الـInkWell بيرسمه أصلاً. للصفوف: مفيش scale خالص — الـoverlay لوحده،
/// عشان القوايم الطويلة ما تهتزش وهي بتتسكرول.
///
/// لما الحركة تتقفل، pressedScale بتبقى 1 فالزرار بيفضل ثابت.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale,
  });

  final Widget child;
  final bool enabled;

  /// نسبة التصغير عند الضغط. null = توكن pressedScale (0.97).
  final double? scale;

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
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down ? (widget.scale ?? motion.pressedScale) : 1,
        duration: motion.fast,
        curve: motion.standardCurve,
        child: widget.child,
      ),
    );
  }
}
