import 'package:flutter/material.dart';

import '../../theme/tokens.dart';

/// أزرار فوق معاينة الكاميرا: تبديل العدسة (شمال) والإغلاق (يمين).
///
/// الملف ده مفصول عن `camera_capture_web.dart` (اللي بيشتغل على الويب بس)
/// عشان الأزرار تبقى قابلة للتست على أي منصة، والتست يثبت العقد اللي
/// عبدالله كسره: الضغط على الزرار بينادي التبديل، والزرار **بيفضل موجود**
/// بعد الضغط، وبيشتغل أكتر من مرة.
class CameraOverlayButtons extends StatelessWidget {
  const CameraOverlayButtons({
    super.key,
    required this.showSwitch,
    required this.switching,
    required this.onSwitch,
    required this.onClose,
    this.switchEnabled = true,
  });

  /// يظهر زرار التبديل؟ الجهاز اللي فيه عدسة واحدة مبيظهرش عنده زرار ميّت.
  ///
  /// مهم: القيمة دي مالهاش علاقة بالضغط. محاولة تبديل فشلت مبتخليش الزرار
  /// يختفي — بتخلي المستخدم يشوف رسالة ويجرّب تاني.
  final bool showSwitch;

  /// التبديل جاري — الزرار بيلفّ على مؤشر ومش بيستقبل ضغط تاني.
  final bool switching;

  final VoidCallback onSwitch;
  final VoidCallback onClose;

  /// التبديل مسموح دلوقتي (مش بيسجّل، ومش بيصوّر).
  final bool switchEnabled;

  @override
  Widget build(BuildContext context) {
    final spacing = context.spacing;
    return Stack(
      children: <Widget>[
        if (showSwitch)
          PositionedDirectional(
            top: spacing.sm,
            start: spacing.sm,
            child: CameraTopButton(
              tooltip: 'تبديل الكاميرا',
              icon: Icons.cameraswitch_rounded,
              busy: switching,
              onPressed: (switching || !switchEnabled) ? null : onSwitch,
            ),
          ),
        PositionedDirectional(
          top: spacing.sm,
          end: spacing.sm,
          child: CameraTopButton(
            tooltip: 'إغلاق',
            icon: Icons.close,
            onPressed: onClose,
          ),
        ),
      ],
    );
  }
}

/// زرار فوق المعاينة: دايرة غامقة + أيقونة فاتحة.
///
/// الدايرة مش زينة: المعاينة ممكن تبقى فاتحة (سما/شمس) وأيقونة بيضة
/// لوحدها بتختفي عليها.
class CameraTopButton extends StatelessWidget {
  const CameraTopButton({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;

  /// بدل الأيقونة: مؤشر انتظار. الزرار نفسه بيفضل في مكانه.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sizes = context.sizes;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.mediaScrimStrong,
      ),
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: busy
            ? SizedBox(
                width: sizes.iconMd,
                height: sizes.iconMd,
                child: CircularProgressIndicator(
                  strokeWidth: Sizes.spinnerStroke,
                  color: colors.onMedia,
                ),
              )
            : Icon(
                icon,
                color: onPressed == null ? colors.onMediaDim : colors.onMedia,
              ),
      ),
    );
  }
}
