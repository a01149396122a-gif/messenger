import 'package:flutter/material.dart';

import '../../../../core/attachments/attachment_size_formatter.dart';
import '../../../../core/attachments/attachment_strings.dart';
import '../../../../core/theme/attachment_colors.dart';

/// فقاعة الملف اللي بيت رفع: شريط تقدم 6dp من اليمين للشمال، نسبة،
/// «المرفوع من الإجمالي»، وزر إلغاء بمساحة لمس 48.
///
/// التحديث: الشاشة اللي بتملكها هي اللي بتحدّث [uploadedBytes] كل 150ms أو
/// عند تغيّر 1% (أيهما أسبق)، والويدجت بيتحرك بـ 150ms.
class UploadProgressBubble extends StatelessWidget {
  const UploadProgressBubble({
    super.key,
    required this.name,
    required this.uploadedBytes,
    required this.totalBytes,
    required this.timeLabel,
    this.onCancel,
  });

  final String name;
  final int uploadedBytes;
  final int totalBytes;
  final String timeLabel;
  final VoidCallback? onCancel;

  double get _progress {
    if (totalBytes <= 0) return 0;
    return (uploadedBytes / totalBytes).clamp(0.0, 1.0).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final percent = (_progress * 100).round();

    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        constraints: BoxConstraints(
          minWidth: 220,
          maxWidth: MediaQuery.sizeOf(context).width * 0.78 > 296
              ? 296
              : MediaQuery.sizeOf(context).width * 0.78,
        ),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: dark ? const Color(0xFF005C4B) : const Color(0xFFE7FFDB),
          borderRadius: const BorderRadiusDirectional.only(
            topStart: Radius.circular(12),
            topEnd: Radius.circular(4),
            bottomStart: Radius.circular(12),
            bottomEnd: Radius.circular(12),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                // زر الإلغاء: مساحة لمس 48 ودائرة مرئية 40.
                Semantics(
                  label: AttachmentStrings.cancelUpload,
                  button: true,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: InkWell(
                      onTap: onCancel,
                      customBorder: const CircleBorder(),
                      child: Center(
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: c.textSecondary.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.left,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: dark ? Colors.white : c.textPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${AttachmentSizeFormatter.format(uploadedBytes)} من '
                        '${AttachmentSizeFormatter.format(totalBytes)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: c.textSecondary,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // RTL: الامتلاء من اليمين للشمال.
            Directionality(
              textDirection: TextDirection.rtl,
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: _progress),
                duration: const Duration(milliseconds: 150),
                builder: (context, value, _) => ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    backgroundColor: c.progressTrack,
                    valueColor: AlwaysStoppedAnimation<Color>(c.progressFill),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                Text(
                  '$percent%',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: c.progressLabel,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                const Spacer(),
                Icon(Icons.schedule_rounded, size: 14, color: c.textSecondary),
                const SizedBox(width: 4),
                Text(
                  timeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: c.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
