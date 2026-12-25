import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import '../../theme/tokens.dart';

/// شارة الكاميرا اللي على أفاتار المستخدم/المجموعة.
///
/// المشكلة اللي بتحلها: الشارة كانت مرسومة مرتين بشكل مختلف — دايرة خضرا
/// بأيقونة سودا في «معلومات المجموعة»، ودايرة سودا بأيقونة خضرا في
/// «بروفايلك». الاتنين من غير حلقة فصل، فالشارة بتلزق في الأفاتار وبتبان
/// جزء منه.
///
/// الحل: مكوّن واحد، والحلقة بلون الخلفية اللي تحته ([ringColor] — العادة
/// لون الشاشة) بسُمك [Sizes.borderWidth]، فبينفصل بصريًا مهما كان لون
/// الأفاتار.
class AvatarEditBadge extends StatelessWidget {
  const AvatarEditBadge({
    super.key,
    required this.onTap,
    required this.ringColor,
    this.icon = Icons.photo_camera_rounded,
    this.size = Sizes.touchTargetMin,
    this.tooltip,
  });

  final VoidCallback? onTap;

  /// لون الخلفية اللي تحت الشارة — الحلقة بتترسم بيه.
  final Color ringColor;

  final IconData icon;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final Color fill = context.colors.accentGold;
    final Widget badge = Material(
      color: fill,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            size: size * 0.5,
            color: context.colors.onAccentGold,
          ),
        ),
      ),
    );

    final Widget ringed = Container(
      padding: const EdgeInsets.all(Sizes.borderWidth),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: ringColor,
      ),
      child: badge,
    );

    if (tooltip == null) return ringed;
    return Tooltip(message: tooltip!, child: ringed);
  }
}
