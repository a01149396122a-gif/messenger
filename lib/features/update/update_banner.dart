import 'package:flutter/material.dart';

import '../../data/app_update.dart';
import '../../data/update_notice.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// شريط هادي أعلى قايمة المحادثات: «نسخة جديدة جاهزة».
///
/// مش نافذة ومش إزعاج: سطر واحد، زرار تحديث، وزرار «بعدين» بيخفيه.
///
/// الشكل من جدول ٨: شريط بخلفية accentGoldSubtle، شريط جانبي ٣px ذهبي، حد
/// سفلي رفيع ذهبي، نص `meta`، وهدف لمس كامل للزرارين.
class UpdateBanner extends StatelessWidget {
  const UpdateBanner({
    super.key,
    required this.onOpen,
    required this.onDismiss,
  });

  final void Function(AppUpdate update) onOpen;
  final void Function(AppUpdate update) onDismiss;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppUpdate?>(
      valueListenable: UpdateNotice.available,
      builder: (context, update, _) {
        if (update == null) return const SizedBox.shrink();
        final colors = context.colors;
        return Container(
          constraints: const BoxConstraints(minHeight: Sizes.pinnedBarMinHeight),
          decoration: BoxDecoration(
            color: colors.accentGoldSubtle,
            border: BorderDirectional(
              start: BorderSide(color: colors.accentGold, width: Space.u3),
              bottom: BorderSide(
                color: colors.accentGoldBorder,
                width: Sizes.dividerThickness,
              ),
            ),
          ),
          padding: const EdgeInsetsDirectional.only(
            start: Space.u12,
            end: Space.u8,
            top: Space.u8,
            bottom: Space.u8,
          ),
          child: Row(
            children: <Widget>[
              Icon(
                Icons.system_update_alt,
                size: Sizes.iconMd,
                color: colors.accentGold,
              ),
              const SizedBox(width: Space.u8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'فيه نسخة أحدث',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.meta.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      update.version.isEmpty
                          ? 'اضغط للتحديث'
                          // الأرقام والـ+ جوّا جملة عربية بيتقلبوا (176+0.3.139
                          // بدل 0.3.139+176) لأن + حرف محايد في الـBiDi.
                          // العزل ده بيخلي الجزء ده يتقري LTR زي ما هو.
                          : 'نسخة \u2066${update.version}\u2069 جاهزة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.meta
                          .copyWith(color: colors.textSecondary),
                    ),
                  ],
                ),
              ),
              // مرن: على شاشة ١٦٦px الأيقونة + الزرار + علامة الإغلاق
              // كانوا بيفيضوا ٤٠px.
              Flexible(
                child: TextButton(
                  onPressed: () => onOpen(update),
                  style: TextButton.styleFrom(
                    // جوه Row: العرض اللانهائي بيكسر التخطيط.
                    minimumSize: const Size(
                      Sizes.touchTargetMin,
                      Sizes.touchTargetMin,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: Space.u8),
                    foregroundColor: colors.primary,
                  ),
                  child: const Text(
                    'تحديث',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'بعدين',
                onPressed: () => onDismiss(update),
                icon: Icon(
                  Icons.close,
                  size: Sizes.iconSm,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
