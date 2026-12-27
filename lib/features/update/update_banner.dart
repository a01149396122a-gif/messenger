import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_update.dart';
import '../../data/update_notice.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// شريط هادي أعلى قايمة المحادثات: «نسخة جديدة جاهزة».
///
/// مش نافذة ومش إزعاج: سطر واحد، زرار تحديث، وزرار «بعدين» بيخفيه.
///
/// الشكل من جدول ٨: شريط بخلفية accentGoldSubtle، شريط جانبي ٣px ذهبي، حد
/// سفلي رفيع ذهبي، نص `meta`، وزرار [FilledButton] بشكل كبسولة.
///
/// الزرار مش بيسيب المستخدم في نص الطريق: بيدخل حالة تحميل فورًا (سبينر
/// مكان النص، والضغط المكرر مقفول)، ولو فتح شاشة التحديث فشل بيفتح رابط
/// الـAPK في المتصفح، ولو ده فشل كمان بيقول للمستخدم بصراحة.
class UpdateBanner extends StatefulWidget {
  const UpdateBanner({
    super.key,
    required this.onOpen,
    required this.onDismiss,
  });

  /// بيفتح شاشة التحديث. بيرجّع Future عشان الشريط يعرف يمسك الفشل.
  final Future<void> Function(AppUpdate update) onOpen;
  final void Function(AppUpdate update) onDismiss;

  @override
  State<UpdateBanner> createState() => _UpdateBannerState();
}

class _UpdateBannerState extends State<UpdateBanner> {
  /// الطلب شغال: السبينر ظاهر والضغط المكرر مقفول.
  bool _opening = false;

  Future<void> _open(AppUpdate update) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      await widget.onOpen(update);
    } catch (_) {
      // شاشة التحديث فشلت: بنفتح رابط الـAPK بره التطبيق بدل ما الزرار
      // يبقى ميّت.
      await _openInBrowser(update);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// الخطة البديلة: رابط الـAPK في المتصفح. لو فشل برضه، رسالة واضحة.
  Future<void> _openInBrowser(AppUpdate update) async {
    var opened = false;
    try {
      opened = await launchUrl(
        update.downloadUrl,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!mounted || opened) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('مش قادر أفتح صفحة التنزيل. جرّب تاني بعد شوية.'),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(Space.u16),
        duration: AppTiming.base.resultHold,
      ),
    );
  }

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
                child: AppFilledButton(
                  onPressed: _opening ? null : () => _open(update),
                  style: FilledButton.styleFrom(
                    // جوه Row: العرض اللانهائي بيكسر التخطيط.
                    minimumSize: const Size(
                      Sizes.touchTargetMin,
                      Sizes.touchTargetMin,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: Space.u16),
                    backgroundColor: colors.primary,
                    foregroundColor: colors.onPrimary,
                    disabledBackgroundColor: colors.card,
                    disabledForegroundColor: colors.textDisabled,
                    // استدارة الزرار الأساسي r12 زي باقي التطبيق
                    // (كانت كبسولة كاملة).
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Radii.r12),
                    ),
                    textStyle: context.typography.button,
                  ),
                  child: _opening
                      ? SizedBox.square(
                          dimension: Sizes.iconSm,
                          child: CircularProgressIndicator(
                            strokeWidth: Sizes.borderWidth,
                            color: colors.onPrimary,
                          ),
                        )
                      : const Text(
                          'تحديث',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
              ),
              IconButton(
                tooltip: 'بعدين',
                onPressed: () => widget.onDismiss(update),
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
