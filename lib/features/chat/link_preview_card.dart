import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/auto_download_settings.dart';
import '../../data/link_preview_service.dart';
import '../../data/media_download_preferences.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';

/// كارت معاينة اللينك تحت نص الرسالة: صورة مصغّرة + عنوان + اسم الموقع.
///
/// الرسالة اللي فيها لينك واحد بس هي اللي بتاخد كارت. لو مفيش معاينة
/// (لينك مش متاح، أو الدالة رجعت فاضي) مبنعرضش حاجة خالص والنص بيفضل زي ما هو.
class MessageLinkPreview extends StatefulWidget {
  const MessageLinkPreview({
    super.key,
    required this.text,
    this.service,
    this.onOpen,
  });

  /// نص الرسالة — اللينك بيتطلع منه.
  final String text;

  /// للاختبارات: خدمة بترجّع معاينة جاهزة من غير شبكة.
  final LinkPreviewService? service;

  /// للاختبارات: بديل فتح اللينك.
  final Future<void> Function(String url)? onOpen;

  @override
  State<MessageLinkPreview> createState() => _MessageLinkPreviewState();
}

class _MessageLinkPreviewState extends State<MessageLinkPreview> {
  String? _url;
  Future<LinkPreview?>? _future;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  @override
  void didUpdateWidget(MessageLinkPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) _prepare();
  }

  /// الطلب بيتعمل مرة واحدة وبيتحفظ في الـ state: إعادة بناء الرسالة
  /// (تمرير، تحديد، تفاعل) مش بتعمل نداء تاني.
  void _prepare() {
    final url = singleLinkIn(widget.text);
    if (url == _url) return;
    _url = url;
    _future = url == null
        ? null
        : (widget.service ?? LinkPreviewService.instance).previewFor(url);
  }

  @override
  Widget build(BuildContext context) {
    final url = _url;
    final future = _future;
    if (url == null || future == null) return const SizedBox.shrink();
    return FutureBuilder<LinkPreview?>(
      future: future,
      builder: (BuildContext context, AsyncSnapshot<LinkPreview?> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        final preview = snapshot.data;
        if (preview == null || !preview.isUseful)
          return const SizedBox.shrink();
        return _card(preview, url);
      },
    );
  }

  Widget _card(LinkPreview preview, String url) {
    final site = preview.siteName?.trim();
    final rawTitle = preview.title?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : url;
    final image = preview.image?.trim();
    final description = preview.description?.trim();
    return Padding(
      padding: EdgeInsets.only(top: context.spacing.sm),
      child: Semantics(
        link: true,
        label: 'معاينة لينك: $title',
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.r12),
          onTap: () => _open(url),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.colors.card,
              borderRadius: BorderRadius.circular(Radii.r12),
              border: Border.all(color: context.colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (image != null && image.isNotEmpty) _thumb(image),
                // خلفية صريحة تحت النص: من غيرها النص كان بيبان فوق
                // الصورة في اللقطات لما الصورة تتحمّل بعد النص.
                ColoredBox(
                  color: context.colors.card,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.spacing.sm,
                      vertical: context.spacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (site != null && site.isNotEmpty)
                          Text(
                            site,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            // اللينك/الدومين اتجاهه LTR دايماً: في RTL الشرطة
                            // الأخيرة كانت بتتنقل لأول النص فيتقري مقلوب.
                            textDirection: TextDirection.ltr,
                            textAlign: TextAlign.right,
                            style: context.texts.labelSmall!
                                .copyWith(color: context.colors.primary),
                          ),
                        SizedBox(height: context.spacing.xs),
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.labelMedium!.copyWith(
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (description != null &&
                            description.isNotEmpty) ...<Widget>[
                          SizedBox(height: context.spacing.xs),
                          Text(
                            description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: context.texts.labelSmall!.copyWith(
                              color: context.colors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// الصورة المصغّرة: لو مش راضية تتحمّل بنشيلها بدل ما نسيب مربع مكسور.
  ///
  /// الصورة دي بتتحمّل لوحدها أول ما الرسالة تظهر، فبتخضع لإعداد التنزيل
  /// التلقائي للصور: لو المستخدم قافله، بنعرض الكارت من غير صورة بدل ما
  /// نستهلك من نت من غير إذنه.
  Future<void> _open(String url) async {
    final handler = widget.onOpen;
    if (handler != null) {
      await handler(url);
      return;
    }
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      // لينك مكسور أو مفيش تطبيق يفتحه — مش بنكسر الشات عشانه.
    }
  }

  Widget _thumb(String image) {
    return _PreviewThumb(image: image);
  }
}

/// صورة الكارت: بتتحمّل لوحدها أول ما الرسالة تظهر، فبتسأل إعداد التنزيل
/// التلقائي الأول. مقفول = مفيش صورة (العنوان والوصف بيفضلوا زي ما هما).
/// عرض فك ترميز صورة كارت اللينك، بالبكسل.
///
/// الكارت ارتفاعه ثابت ١١٠ وعرضه عرض الرسالة، لكن صورة المعاينة بتيجي من
/// المواقع بأبعادها الأصلية (١٢٠٠×٦٣٠ أو أكبر). من غير cacheWidth فلاتر
/// بيفكها بأبعادها الأصلية ويصغّرها بعدين، فكل كارت في الشاشة بياكل ذاكرة
/// أكبر من اللي بيعرضه بمرات. السقف ١٠٨٠ بكسل عشان الشاشات الكبيرة.
int previewThumbDecodeWidth(double logicalWidth, double devicePixelRatio) {
  final px = (logicalWidth * devicePixelRatio).round();
  if (px < 240) return 240;
  if (px > 1080) return 1080;
  return px;
}

class _PreviewThumb extends StatefulWidget {
  const _PreviewThumb({required this.image});

  final String image;

  @override
  State<_PreviewThumb> createState() => _PreviewThumbState();
}

class _PreviewThumbState extends State<_PreviewThumb> {
  bool _allowed = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final ok =
        await MediaDownloadPreferences.instance.permits(MediaKind.images);
    if (!mounted) return;
    setState(() {
      _allowed = ok;
      _checked = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || !_allowed) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        return Image.network(
          widget.image,
          height: 110,
          width: double.infinity,
          fit: BoxFit.cover,
          cacheWidth: previewThumbDecodeWidth(
            width,
            MediaQuery.devicePixelRatioOf(context),
          ),
          errorBuilder:
              (BuildContext context, Object error, StackTrace? stack) =>
                  const SizedBox.shrink(),
          loadingBuilder: (
            BuildContext context,
            Widget child,
            ImageChunkEvent? progress,
          ) {
            if (progress == null) return child;
            return SizedBox(
              height: 110,
              width: double.infinity,
              child: ColoredBox(color: context.colors.card),
            );
          },
        );
      },
    );
  }
}
