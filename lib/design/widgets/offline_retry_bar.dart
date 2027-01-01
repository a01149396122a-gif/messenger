import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شريط «مفيش نت» الهادي، بنسخة زرار «جرّب تاني».
///
/// اسمه [OfflineRetryBar] مش [OfflineStrip]: فيه كمان شريط رفيع بيقرا
/// حالة الشبكة بنفسه في `design/widgets/offline_strip.dart`، والاسمين
/// المتشابهين كانوا بيخليك تشك أي واحد بيتستخدم.
///
/// مش حوار ومش حاجز: سطر واحد فوق المحتوى بيقول للمستخدم إن اللي بيشوفه
/// مش محدّث، وبيفضل مكانه لحد ما الاتصال يرجع. بيطلع وينزل بحركة
/// [AppMotion.normal] طالعة و[AppMotion.fast] نازلة، ولو عليه زرار هدفه
/// [Sizes.touchTargetMin] وإلا ارتفاعه [Sizes.pinnedBarMinHeight].
class OfflineRetryBar extends StatelessWidget {
  const OfflineRetryBar({
    super.key,
    this.message = 'مفيش اتصال بالنت — اللي بتشوفه مش محدّث.',
    this.onRetry,
    this.retryLabel = 'جرّب تاني',
  });

  final String message;

  /// لو موجود، الشريط بيتحوّل لصف بزرار إعادة محاولة.
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tappable = onRetry != null;
    return Container(
      constraints: BoxConstraints(
        minHeight: tappable ? Sizes.touchTargetMin : Sizes.pinnedBarMinHeight,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        border: BorderDirectional(
          start: BorderSide(
            color: colors.warning,
            width: Space.u3,
          ),
          bottom: BorderSide(
            color: colors.border,
            width: Sizes.dividerThickness,
          ),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.u12,
        vertical: Space.u8,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.wifi_off_rounded,
            size: Sizes.iconXs,
            color: colors.warning,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            // liveRegion: الشريط بيظهر لوحده لما النت يقطع، وبيختفي لما
            // يرجع. من غير الإعلان ده قارئ الشاشة ما بيقولش للمستخدم إن
            // اللي بيشوفه مش محدّث — وهو مش هيلاحظ شريط ظهر في نص الشاشة.
            child: Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: context.typography.meta
                    .copyWith(color: colors.textSecondary),
              ),
            ),
          ),
          if (tappable)
            // مرن: على شاشة ١٦٦px الزرار + النص كانوا بيفيضوا ٣٧px.
            Flexible(
              child: TextButton(
                onPressed: onRetry,
                style: TextButton.styleFrom(
                  // جوه Row: العرض اللانهائي بيكسر التخطيط.
                  minimumSize: const Size(
                    Sizes.touchTargetMin,
                    Sizes.touchTargetMin,
                  ),
                  foregroundColor: colors.primary,
                ),
                child: Text(
                  retryLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
