import 'package:flutter/material.dart';

import '../../../theme/tokens.dart';
import '../../../design/widgets/design.dart';

/// قطر الزر الدائري الواحد في الشات (المايك/الإرسال).
///
/// 48، وبيكبر مع تكبير الخط بنفس السقف في كل مكان — عشان المايك في
/// الكومبوزر وزر الإرسال في شريط التسجيل وmedia_preview يفضلوا نفس
/// الحجم بالظبط مهما كان حجم خط النظام.
double chatCircleActionSize(BuildContext context) =>
    MediaQuery.textScalerOf(context)
        .scale(Sizes.sendButton)
        .clamp(Sizes.sendButton, Sizes.sendButton * 1.2);

/// الزر الدائري الواحد: دايرة مصمتة بلون الأكسنت وأيقونة سوداء.
///
/// قبل كده كل مكان كان بيرسم الدايرة بطريقته: المايك في الكومبوزر دايرة
/// خضرا، وزر الإرسال في media_preview نفس الحكاية، لكن سهم الإرسال في
/// شريط التسجيل طلع دايرة غامقة بحد رفيع وسهم أخضر — نفس الشاشة وفيها
/// تلات أشكال. دلوقتي في مكوّن واحد، والحجم بييجي من [chatCircleActionSize].
class ChatCircleAction extends StatelessWidget {
  const ChatCircleAction({
    super.key,
    required this.child,
    required this.onPressed,
    this.size,
    this.background,
    this.border,
    this.shadow,
    this.semanticLabel,
  });

  /// الأيقونة أو المؤشر اللي جوه الدايرة.
  final Widget child;

  /// null = الزر معطّل (بيفضل بنفس الشكل، ومابيردش على اللمس).
  final VoidCallback? onPressed;

  final double? size;
  final Color? background;
  final BorderSide? border;
  final List<BoxShadow>? shadow;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final double side = size ?? chatCircleActionSize(context);
    Widget content = Center(child: child);
    if (semanticLabel != null) {
      content = Semantics(button: true, label: semanticLabel, child: content);
    }
    return SizedBox(
      width: side,
      height: side,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: shadow ?? context.shadows.goldGlow,
        ),
        child: Pressable(
          haptic: PressHaptic.impact,
          borderRadius: BorderRadius.circular(side / 2),
          enabled: onPressed != null,
          child: Material(
            color: background ?? context.p.accent,
            shape: CircleBorder(side: border ?? BorderSide.none),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: onPressed, child: content),
          ),
        ),
      ),
    );
  }
}
