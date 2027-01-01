import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';
import './pressable.dart';

/// الزر العائم الواحد في التطبيق: ٥٦dp، استدارة ١٦، خلفية ذهبية، حد ذهبي،
/// أيقونة على الذهبي وتوهج ذهبي — نفس المواصفة اللي زر «محادثة جديدة»
/// كان متعمول بيها جوّه chat_list_screen.
///
/// ليه مكوّن: كان في زرين عائمين بشكلين مختلفين لنفس الدور (قائمة
/// المحادثات ومكالمات جديدة)، والتاني كان `FloatingActionButton` خام
/// بياخد لون M3 التلقائي (أخضر باهت) — يعني نفس الوظيفة بلونين.
///
/// الشكل مش بيتغيّر بالحالة: العائم مالوش حالة معطّلة في التطبيق، فلو
/// احتاجها زر بيسيب `onPressed` بـnull والمكوّن بيقفل اللمس بس.
class AppFab extends StatelessWidget {
  const AppFab({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.innerKey,
  });

  /// التلميح ونص قارئ الشاشة (الاتنين من نفس النص).
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  /// مفتاح العنصر الداخلي (التستات بتدوّر على `new_chat_fab` جوّه اللمس).
  final Key? innerKey;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final enabled = onPressed != null;
    return Tooltip(
      message: label,
      // نفس سبب القايمة: الـTooltip بيضيف اسم، والـSemantics تحته بيضيف
      // نفس الاسم، فبيتقال مرتين.
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        label: label,
        child: Pressable(
          enabled: enabled,
          // العائم بيتصغّر زي أي زرار (0.97)، ومش بياخد طبقة الضغط:
          // الخلفية كارت والطبقة فوقها بتغمّق الشكل بدل ما تبان لمسة.
          scale: 1,
          borderRadius: BorderRadius.circular(Radii.r16),
          child: Material(
            color: colors.accentGold,
            borderRadius: BorderRadius.circular(Radii.r16),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onPressed,
              child: Container(
                key: innerKey,
                width: Sizes.fab,
                height: Sizes.fab,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(Radii.r16),
                  border: Border.all(
                    color: colors.accentGoldBorder,
                    width: Sizes.borderWidth,
                  ),
                  boxShadow: context.shadows.goldGlow,
                ),
                child: Icon(
                  icon,
                  size: Sizes.iconLg,
                  color: colors.onAccentGold,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
