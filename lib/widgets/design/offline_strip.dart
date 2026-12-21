import 'package:flutter/material.dart';

import '../../data/network_status.dart';
import '../../theme/design_tokens.dart';

/// شريط «مفيش نت» الرفيع تحت الهيدر (جدول ٢ صف ٤١).
///
/// بيظهر لما الشبكة تقطع: بيرتفع من 0 لارتفاعه مع fade في 200ms، وبينزل
/// في 120ms لما ترجع. مش عنصر جديد في الشكل — ده الشريط اللي المواصفة
/// بتحدده للشاشتين ٤ و٦.
///
/// الارتفاع والحالة من [NetworkStatus] مباشرة، فالشريطين (القايمة والمحادثة)
/// بيتحركوا مع بعض من غير أي حالة محلية.
class OfflineStrip extends StatelessWidget {
  const OfflineStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final motion = context.motion;
    return ValueListenableBuilder<bool>(
      valueListenable: NetworkStatus.instance.online,
      builder: (context, online, _) {
        final visible = !online;
        return TweenAnimationBuilder<double>(
          key: ValueKey<bool>(visible),
          tween: Tween<double>(begin: visible ? 0 : 1, end: visible ? 1 : 0),
          duration: visible ? motion.normal : motion.fast,
          curve: visible ? motion.standardCurve : motion.exitCurve,
          builder: (context, t, child) => ExcludeSemantics(
            // وهو مخفي مش بيتقري لقارئ الشاشة، ومش بيمسك أي لمس.
            excluding: !visible,
            child: IgnorePointer(
              ignoring: !visible,
              child: ClipRect(
                child: Align(
                  alignment: AlignmentDirectional.topStart,
                  heightFactor: t,
                  child: Opacity(opacity: t, child: child),
                ),
              ),
            ),
          ),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsetsDirectional.symmetric(
              horizontal: Space.u12,
              vertical: Space.u6,
            ),
            color: context.colors.warning,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Icon(
                  Icons.cloud_off_rounded,
                  size: Sizes.iconSm,
                  color: context.colors.onWarning,
                ),
                SizedBox(width: Space.u8),
                Flexible(
                  child: Text(
                    'مفيش نت — الرسايل بتستنى وبتتبعت لوحدها لما الشبكة ترجع',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.meta.copyWith(
                      color: context.colors.onWarning,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
