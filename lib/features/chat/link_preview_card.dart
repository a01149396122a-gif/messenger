import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/link_preview_service.dart';
import '../../theme/app_theme.dart';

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
        if (preview == null || !preview.isUseful) {
          // مفيش معاينة (فشل الشبكة/الموقع بيرفض): لازم يفضل فيه عنصر
          // لينك في الشجرة، والضغط يفتح اللينك.
          return _bareLink(url);
        }
        return _card(preview, url);
      },
    );
  }

  Widget _card(LinkPreview preview, String url) {
    final site = preview.siteName?.trim();
    final rawTitle = preview.title?.trim();
    final title = (rawTitle != null && rawTitle.isNotEmpty) ? rawTitle : url;
    final image = preview.image?.trim();
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.spacing.sm),
      child: Semantics(
        link: true,
        label: 'معاينة لينك: $title',
        child: InkWell(
          borderRadius: BorderRadius.circular(context.tokens.radii.pill),
          onTap: () => _open(url),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.tokens.surface,
              borderRadius: BorderRadius.circular(context.tokens.radii.pill),
              border: Border.all(color: context.tokens.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (image != null && image.isNotEmpty) _thumb(image),
                Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: context.tokens.spacing.sm,
                    vertical: context.tokens.spacing.sm,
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
                          style: context.texts.labelSmall!.copyWith(color: context.colors.primary),
                        ),
                      SizedBox(height: context.tokens.spacing.xs),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.labelMedium!.copyWith(
                          color: context.tokens.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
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
  Widget _thumb(String image) {
    return Image.network(
      image,
      height: 110,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (BuildContext context, Object error, StackTrace? stack) =>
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
          child: ColoredBox(color: context.tokens.surfaceSubtle),
        );
      },
    );
  }

  /// لينك بسيط لما المعاينة ما توصلش: اسم الموقع + سهم، وليه semantics
  /// link وضغط بيفتح المتصفح.
  Widget _bareLink(String url) {
    final uri = Uri.tryParse(url);
    final host = (uri?.host.isNotEmpty ?? false) ? uri!.host : url;
    return Padding(
      padding: EdgeInsets.only(top: context.tokens.spacing.sm),
      child: Semantics(
        link: true,
        label: 'فتح اللينك: $host',
        child: InkWell(
          borderRadius: BorderRadius.circular(context.tokens.radii.pill),
          onTap: () => _open(url),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            padding: EdgeInsets.symmetric(
              horizontal: context.tokens.spacing.sm,
              vertical: context.tokens.spacing.sm,
            ),
            decoration: BoxDecoration(
              color: context.tokens.surface,
              borderRadius: BorderRadius.circular(context.tokens.radii.pill),
              border: Border.all(color: context.tokens.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.link_rounded,
                  size: 16,
                  color: context.tokens.textSecondary,
                ),
                SizedBox(width: context.tokens.spacing.xs),
                Flexible(
                  child: Text(
                    host,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelMedium?.copyWith(
                      color: context.tokens.textSecondary,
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

  Future<void> _open(String url) async {
    final handler = widget.onOpen;
    if (handler != null) {
      await handler(url);
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      if (kIsWeb) {
        // على الويب externalApplication مش مدعوم وبيطلع about:blank.
        await launchUrl(uri, webOnlyWindowName: '_blank');
      } else {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // لينك مكسور أو مفيش تطبيق يفتحه — مش بنكسر الشات عشانه.
    }
  }
}
