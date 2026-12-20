import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../../core/attachments/attachment_limits.dart';
import '../../../../core/attachments/attachment_size_formatter.dart';
import '../../../../core/attachments/attachment_strings.dart';
import '../../../../core/theme/attachment_colors.dart';
import '../../../../data/network_status.dart';

/// شارة الحجم اللي بتظهر لما الملف يعدّي 10 ميجا.
///
/// تحذير مش منع: الملف مسموح لحد 50، بس المستخدم لازم يعرف إنه كبير قبل
/// ما يبعت (باقة/وقت رفع).
class SizePillBadge extends StatelessWidget {
  const SizePillBadge({super.key, required this.bytes});

  final int bytes;

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: c.warningContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.info_outline_rounded, size: 16, color: c.warningMain),
          const SizedBox(width: 6),
          Text(
            AttachmentSizeFormatter.format(bytes),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: c.warningMain,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// بانر استهلاك الباقة: بيظهر بس لو الجهاز على شبكة موبايل والملف >= 10
/// ميجا. مش بيمنع الإرسال.
class MobileDataBanner extends StatelessWidget {
  const MobileDataBanner({super.key, required this.bytes});

  final int bytes;

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      margin: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: c.warningContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.warningBorder, width: 1),
      ),
      child: Row(
        children: <Widget>[
          Icon(Icons.data_usage_rounded, size: 20, color: c.warningMain),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AttachmentStrings.dataWarning(
                AttachmentSizeFormatter.format(bytes),
              ),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                height: 1.4,
                color: c.warningMain,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// شاشة معاينة المرفق قبل الإرسال: الصور والفيديو على خلفية داكنة دايمًا،
/// والمستندات كارت، وشريط سفلي فيه التعليق وزر الإرسال.
///
/// [onMobileData] لو اتمرر بياخد الأولوية (اختبارات)، وإلا بيتقرا من
/// [NetworkStatus] — نوع الشبكة الحقيقي من البلجن.
class AttachmentPreviewScreen extends StatefulWidget {
  const AttachmentPreviewScreen({
    super.key,
    required this.name,
    required this.bytes,
    required this.mime,
    this.imageBytes,
    this.onMobileData,
  });

  final String name;
  final int bytes;
  final String mime;
  final Uint8List? imageBytes;

  /// true/false صريح للاختبارات؛ null = اقرا من الشبكة الحقيقية.
  final bool? onMobileData;

  bool get isImage => mime.startsWith('image/');
  bool get isVideo => mime.startsWith('video/');

  @override
  State<AttachmentPreviewScreen> createState() =>
      _AttachmentPreviewScreenState();
}

class _AttachmentPreviewScreenState extends State<AttachmentPreviewScreen> {
  final TextEditingController _caption = TextEditingController();

  @override
  void dispose() {
    _caption.dispose();
    super.dispose();
  }

  bool get _showBadge => widget.bytes >= AttachmentLimits.largeFileWarningBytes;

  @override
  Widget build(BuildContext context) {
    final c = AttachmentColors.of(context);
    final media = widget.isImage || widget.isVideo;

    return Scaffold(
      backgroundColor: media ? const Color(0xFF0B141A) : c.surfaceDialog,
      appBar: AppBar(
        toolbarHeight: 56,
        backgroundColor: media ? const Color(0xFF0B141A) : c.surfaceDialog,
        foregroundColor: media ? Colors.white : c.textPrimary,
        leading: IconButton(
          tooltip: 'اقفل',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        actions: <Widget>[
          if (_showBadge)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Center(child: SizePillBadge(bytes: widget.bytes)),
            ),
        ],
      ),
      body: Column(
        children: <Widget>[
          Expanded(
            child: media ? _mediaView() : _documentCard(c),
          ),
          if (_showBadge &&
              (widget.onMobileData ?? NetworkStatus.instance.isMobile))
            MobileDataBanner(bytes: widget.bytes),
          _bottomBar(c, media),
        ],
      ),
    );
  }

  Widget _mediaView() {
    final bytes = widget.imageBytes;
    return Center(
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          if (bytes != null)
            Image.memory(bytes, fit: BoxFit.contain)
          else
            const Icon(
              Icons.videocam_rounded,
              size: 64,
              color: Color(0xFF8696A0),
            ),
          if (widget.isVideo)
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: Color(0xB30B141A),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.play_arrow_rounded,
                color: Colors.white,
                size: 40,
              ),
            ),
          // مدة/حجم الفيديو أسفل يسار المشغّل.
          if (widget.isVideo)
            PositionedDirectional(
              bottom: 16,
              start: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xB30B141A),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  AttachmentSizeFormatter.format(widget.bytes),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _documentCard(AttachmentColors c) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: c.fileChipBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.borderDialog, width: 1),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: c.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: Icon(
                Icons.insert_drive_file_outlined,
                size: 24,
                color: c.errorMain,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      widget.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: c.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_extensionOf(widget.name)} • '
                    '${AttachmentSizeFormatter.format(widget.bytes)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: c.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(AttachmentColors c, bool media) {
    return SafeArea(
      top: false,
      child: Container(
        color: media ? const Color(0xFF0B141A) : c.surfaceDialog,
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Row(
          children: <Widget>[
            Expanded(
              child: TextField(
                controller: _caption,
                style: TextStyle(
                  fontSize: 15,
                  color: media ? Colors.white : c.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText: 'اكتب تعليق...',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    color: media ? const Color(0xFF8696A0) : c.textSecondary,
                  ),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 48,
              height: 48,
              child: Material(
                color: c.primaryMain,
                shape: const CircleBorder(),
                child: InkWell(
                  onTap: () => Navigator.of(context)
                      .pop(_caption.text.trim()),
                  child: Icon(
                    Icons.send_rounded,
                    color: c.onPrimary,
                    size: 22,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return 'ملف';
    return name.substring(dot + 1).toUpperCase();
  }
}
