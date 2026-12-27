import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'video_bubble.dart' show VideoFailureReason, videoFailureText;

/// مربع الميديا اللي لسه ما اتنزّلتش والتحميل التلقائي مقفول.
///
/// الحالات التلاتة مختلفة عن بعضها عن قصد:
/// - **لسه ما نزّلناهوش**: نوع المحتوى وحجمه التقريبي وزرار «نزّل». مش
///   خطأ، ومينفعش يبان زي الفشل.
/// - **بيتنزّل**: نسبة حقيقية من بايتات التنزيل، والزرار بيختفي عشان
///   مايتداسش مرتين.
/// - **فشل**: السبب مصنّف (نت/صلاحية/تلف) وزرار «حاول تاني».
class ManualMediaBox extends StatelessWidget {
  const ManualMediaBox({
    super.key,
    required this.kindLabel,
    required this.sizeLabel,
    required this.onDownload,
    this.progress,
    this.failure,
    this.width,
    this.height,
  });

  /// «صورة» / «فيديو» / «رسالة صوتية».
  final String kindLabel;

  /// الحجم التقريبي جاهز (مثال: ` · ٢ م.ب`)، أو فاضي لو مش معروف.
  final String sizeLabel;

  /// نسبة التنزيل (٠‑١)، أو null لو مش بيتنزّل دلوقتي.
  final double? progress;

  /// سبب الفشل، أو null لو لسه ما فشلش.
  final VideoFailureReason? failure;

  /// التنزيل أو إعادة المحاولة.
  final VoidCallback onDownload;

  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final bool failed = failure != null;
    final bool downloading = progress != null;
    // إعادة المحاولة مفيدة في النت والمجهول بس. «مش مسموح» و«الملف تلف»
    // مابيتصلحوش بالدوس تاني، فوجود «حاول تاني» فيهم كان بيخلي المستخدم
    // يدوس للأبد على سبب مش هيتغير.
    final bool retryable = !failed ||
        failure == VideoFailureReason.offline ||
        failure == VideoFailureReason.unknown;
    return GestureDetector(
      // دوسة على المربع كله بتنزّل، مش الزرار بس — مساحة أكبر للإيد.
      // وقت التنزيل مفيش دوس: كان كل دوسة بتبدأ محاولة تانية فوق الشغالة.
      onTap: (downloading || !retryable) ? null : onDownload,
      child: Container(
        width: width,
        height: height,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.u12,
          vertical: Space.u12,
        ),
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: BorderRadius.circular(context.radii.lg),
          border: Border.all(color: context.colors.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              failed
                  ? Icons.error_outline
                  : (downloading
                      ? Icons.downloading_rounded
                      : Icons.download_rounded),
              size: Sizes.iconMd,
              color: failed ? context.colors.danger : context.colors.primary,
            ),
            const SizedBox(height: Space.u6),
            Text(
              failed
                  ? mediaFailureText(failure!)
                  : (downloading
                      ? 'بننزّل… ${Ar.number((progress! * 100).round())}٪'
                      : '$kindLabel$sizeLabel'),
              textAlign: TextAlign.center,
              style: context.typography.meta.copyWith(
                color: failed
                    ? context.colors.danger
                    : context.colors.textSecondary,
              ),
            ),
            // فشل مش قابل للإعادة (مش مسموح/تلف): بابل واحد بنص السبب بس،
            // من غير زرار.
            if (!downloading && retryable) ...<Widget>[
              const SizedBox(height: Space.u4),
              SizedBox(
                height: Sizes.touchTargetMin,
                child: TextButton(
                  onPressed: onDownload,
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.primary,
                    // مساحة لمس ٤٨×٤٨ على الأقل — الزرار كان بارتفاع سطر.
                    minimumSize: const Size(
                      Sizes.touchTargetMin,
                      Sizes.touchTargetMin,
                    ),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: Space.u16,
                    ),
                  ),
                  child: Text(failed ? 'حاول تاني' : 'نزّل'),
                ),
              ),
            ],
            if (downloading) ...<Widget>[
              const SizedBox(height: Space.u6),
              ClipRRect(
                borderRadius: BorderRadius.circular(Corners.small),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3, // design-lint: ok (شريط تقدم صغير جوه المربع)
                  backgroundColor: context.colors.border,
                  color: context.colors.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// نص الفشل محايد للنوع: المربع ده بيستخدم للصور والصوت والملفات كمان،
/// ونص الفيديو («الفيديو محتاج يتنزّل») كان بيطلع على صورة.
String mediaFailureText(VideoFailureReason reason) {
  switch (reason) {
    case VideoFailureReason.offline:
      return 'مفيش نت — لازم تنزّله الأول';
    case VideoFailureReason.denied:
      return 'مش مسموح تشوف الملف ده';
    case VideoFailureReason.broken:
      return 'الملف تلف أو مش قابل للفتح';
    case VideoFailureReason.unknown:
      return 'مش قادر أحمّل الملف';
  }
}
