import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/attachments/attachment_strings.dart';
import '../../../../core/theme/attachment_colors.dart';

/// نتيجة ديالوج الخطأ: يفتح نفس الـ Picker تاني، يقفل، ولا إلغاء.
enum AttachmentErrorAction { pickAnother, cancel, dismiss }

enum AttachmentErrorKind { oversize, unsupported }

/// ديالوج «الملف كبير» / «نوع مش مدعوم» — في نص الشاشة، مش سنيك بار ولا
/// كارت جوه الشات: الملف ما اترفعش أصلًا، فمفيش فقاعة فاشلة في السجل.
///
/// المقاسات من المواصفة: عرض min(عرض الشاشة − 48، 360)، استدارة 20، إطار
/// 1dp، حشوة 24/20/20، دائرة أيقونة 56 والأيقونة 28، شريحة ملف 36 بـ LTR،
/// وزرّين أفقيين بيتحوّلوا عمودي لو تكبير الخط > 1.3.
Future<AttachmentErrorAction> showAttachmentErrorDialog(
  BuildContext context, {
  required AttachmentErrorKind kind,
  required String fileName,
  String? fileSize,
  String? extension,
}) async {
  final action = await showDialog<AttachmentErrorAction>(
    context: context,
    barrierDismissible: true,
    barrierColor: AttachmentColors.of(context).barrierScrim,
    builder: (dialogContext) => AttachmentErrorDialog(
      kind: kind,
      fileName: fileName,
      fileSize: fileSize,
      extension: extension,
    ),
  );
  return action ?? AttachmentErrorAction.dismiss;
}

class AttachmentErrorDialog extends StatelessWidget {
  const AttachmentErrorDialog({
    super.key,
    required this.kind,
    required this.fileName,
    this.fileSize,
    this.extension,
  });

  final AttachmentErrorKind kind;
  final String fileName;
  final String? fileSize;
  final String? extension;

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    final width = MediaQuery.sizeOf(context).width;
    final scaler = MediaQuery.textScalerOf(context);
    final stacked = scaler.scale(1) > 1.3;
    final oversize = kind == AttachmentErrorKind.oversize;

    final title =
        oversize ? AttachmentStrings.oversizeTitle : AttachmentStrings.unsupportedTitle;
    final body = oversize
        ? AttachmentStrings.oversizeBody(fileSize ?? '')
        : AttachmentStrings.unsupportedBody(extension ?? '');

    // خط الأزرار بياخد عائلة الخط من النص المحيط (خط النظام)، وإلا بيطلع
    // مربعات في بيئة مافيهاش خط عربي.
    final buttonTextStyle = DefaultTextStyle.of(context).style.merge(
          const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        );

    final primary = FilledButton(
      onPressed: () {
        HapticFeedback.selectionClick();
        Navigator.of(context).pop(AttachmentErrorAction.pickAnother);
      },
      style: FilledButton.styleFrom(
        backgroundColor: c.primaryMain,
        foregroundColor: c.onPrimary,
        minimumSize: const Size.fromHeight(48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        textStyle: buttonTextStyle,
      ),
      child: const Text(AttachmentStrings.pickAnother),
    );

    final secondary = OutlinedButton(
      onPressed: () => Navigator.of(context).pop(AttachmentErrorAction.cancel),
      style: OutlinedButton.styleFrom(
        foregroundColor: c.primaryActionText,
        minimumSize: const Size(96, 48),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        side: BorderSide(color: c.borderSecondary, width: 1),
        textStyle: buttonTextStyle,
      ),
      child: const Text(AttachmentStrings.cancel),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24),
        child: Container(
          width: width - 48 > 360 ? 360 : width - 48,
          padding: const EdgeInsets.only(
            top: 24,
            bottom: 20,
            left: 20,
            right: 20,
          ),
          decoration: BoxDecoration(
            color: c.surfaceDialog,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.borderDialog, width: 1),
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: c.errorContainer,
                    borderRadius: BorderRadius.circular(28),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    oversize
                        ? Icons.file_upload_off
                        : Icons.block_rounded,
                    size: 28,
                    color: c.errorMain,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: c.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                // شريحة اسم الملف: LTR عشان امتداد زي .mp4 ما يتقلبش.
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: c.fileChipBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        Icons.insert_drive_file_outlined,
                        size: 16,
                        color: c.textSecondary,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            fileName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.left,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: c.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  body,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w400,
                    height: 1.5,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                if (stacked)
                  Column(
                    children: <Widget>[
                      SizedBox(width: double.infinity, child: primary),
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: secondary),
                    ],
                  )
                else
                  Row(
                    children: <Widget>[
                      Expanded(child: primary),
                      const SizedBox(width: 12),
                      secondary,
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
