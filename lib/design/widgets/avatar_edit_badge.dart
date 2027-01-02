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
///
/// **المقاس والمكان (طلب عبدالله، 2026-12-31):** الشارة كانت ٤٨dp في
/// البروفايل والمجموعة و٣٢dp في الإعدادات، ومرسومة **جوه** الدايرة
/// (نصها فوق الصورة). طلب إنها تبقى أصغر، وتطلع **برّه** الصورة المدورة،
/// وعلى جنب بعيد عنها بمسافة سنة. بقى القطر [defaultSize] (٢٤dp)، وحدودها
/// بتتحط في **ركن** صندوق الأفاتار (`bottom: 0, end: 0`) — الركن برّه
/// الدايرة دايمًا، فبينها وبين الصورة فاصل صغير (٤–٥dp على أفاتار ٨٤–٨٦،
/// وحوالي ١٢dp على أفاتار البروفايل ١٢٠) من غير ما تلمسها.
///
/// **ليه الأركان بالظبط ومش سالب:** `RenderBox.hitTest` بيرفض أي نقطة برّه
/// مقاس الأب، فلو الشارة طلعت برّه صندوق الأفاتار بالكامل (زي
/// `bottom: -Space.u4`) الجزء اللي برّه بيبان ومش بيتضغط. الركن جوه
/// الصندوق، فكل الشارة قابلة للضغط.
class AvatarEditBadge extends StatelessWidget {
  const AvatarEditBadge({
    super.key,
    required this.onTap,
    required this.ringColor,
    this.icon = Icons.photo_camera_rounded,
    this.size = defaultSize,
    this.tooltip,
  });

  /// قطر الشارة الافتراضي. كان `Sizes.touchTargetMin` (٤٨) — أكبر من نص
  /// أفاتار الإعدادات (٨٤) — وده اللي عبدالله اشتكى منه.
  static const double defaultSize = 24;

  final VoidCallback? onTap;

  /// لون الخلفية اللي تحت الشارة — الحلقة بتترسم بيه.
  final Color ringColor;

  final IconData icon;
  final double size;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final Color fill = context.colors.accentGold;
    // design-lint: ok (الشارة 24×24 بصرية — الأفاتار حواليها ٨٤dp بيفتح
    // نفس الشاشة، فهدف اللمس الحقيقي ٨٤ مش ٢٤)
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
