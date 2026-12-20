import 'package:flutter/material.dart';

import '../../../../core/attachments/attachment_size_formatter.dart';
import '../../../../core/attachments/attachment_strings.dart';
import '../../../../core/theme/attachment_colors.dart';

/// نوع شريحة حالة الرفع جوه فقاعة الرسالة.
enum UploadStatusKind { failed, offline, pausedOffline }

/// شريحة حالة الرفع: فشل / النت قطع / متوقف مؤقتًا.
///
/// النصوص من [AttachmentStrings] (حرفية زي المواصفة)، والأزرار بارتفاع 48،
/// والخلفية من مجموعة ألوان الحالات.
class UploadStatusCard extends StatelessWidget {
  const UploadStatusCard({
    super.key,
    required this.kind,
    this.uploadedBytes = 0,
    this.totalBytes = 0,
    this.attempt = 1,
    this.gaveUp = false,
    this.onRetry,
    this.onCancel,
  });

  final UploadStatusKind kind;
  final int uploadedBytes;
  final int totalBytes;

  /// رقم المحاولة الحالية (1..3) في حالة انقطاع النت.
  final int attempt;

  /// خلصت المحاولات التلاتة ولسه مفيش نت.
  final bool gaveUp;

  final VoidCallback? onRetry;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    final warning = kind != UploadStatusKind.failed;

    final IconData icon = switch (kind) {
      UploadStatusKind.failed => Icons.error_outline_rounded,
      UploadStatusKind.offline => Icons.wifi_off_rounded,
      UploadStatusKind.pausedOffline => Icons.wifi_off_rounded,
    };

    final String title = switch (kind) {
      UploadStatusKind.failed => AttachmentStrings.failedTitle,
      UploadStatusKind.offline => AttachmentStrings.offlineTitle,
      UploadStatusKind.pausedOffline => AttachmentStrings.pausedTitle,
    };

    final String body = switch (kind) {
      UploadStatusKind.failed => AttachmentStrings.failedBody,
      UploadStatusKind.offline => gaveUp
          ? AttachmentStrings.offlineGaveUp
          : AttachmentStrings.offlineTrying(attempt),
      UploadStatusKind.pausedOffline => AttachmentStrings.pausedBody(
          AttachmentSizeFormatter.format(uploadedBytes),
          AttachmentSizeFormatter.format(totalBytes),
        ),
    };

    final bg = warning ? c.warningContainer : c.errorContainer;
    final fg = warning ? c.warningMain : c.errorMain;
    final secondaryLabel =
        kind == UploadStatusKind.failed ? AttachmentStrings.delete : AttachmentStrings.cancel;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(icon, size: 18, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: fg,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton(
                    onPressed: onRetry,
                    style: FilledButton.styleFrom(
                      backgroundColor: c.primaryMain,
                      foregroundColor: c.onPrimary,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: const Text(
                      AttachmentStrings.retry,
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: onCancel,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: fg,
                    minimumSize: const Size(96, 48),
                    side: BorderSide(color: c.borderSecondary, width: 1),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: Text(
                    secondaryLabel,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
