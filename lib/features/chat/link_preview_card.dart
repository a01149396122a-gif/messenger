import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/auto_download_settings.dart';
import '../../data/external_link.dart';
import '../../data/link_preview_service.dart';
import '../../data/media_download_preferences.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import 'cached_media_image.dart';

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
  /// آخر معاينة ظهرت: بتفضل على الشاشة لحد ما الجديدة تجهز، بدل ما
  /// الكارت يختفي ويرجع تاني مع كل تغيير في نص الرسالة.
  LinkPreview? _shown;

  void _prepare() {
    final url = singleLinkIn(widget.text);
    if (url == _url) return;
    _url = url;
    if (url == null) _shown = null;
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
          final shown = _shown;
          if (shown == null) return const SizedBox.shrink();
          return _card(shown, url);
        }
        final preview = snapshot.data;
        if (preview == null || !preview.isUseful) {
          _shown = null;
          return const SizedBox.shrink();
        }
        _shown = preview;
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
          borderRadius: BorderRadius.circular(Corners.medium),
          onTap: () => _open(url),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: context.colors.card,
              borderRadius: BorderRadius.circular(Corners.medium),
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
                          style: context.texts.labelSmall!.copyWith(color: context.colors.primary),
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
                      if (description != null && description.isNotEmpty) ...<Widget>[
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
    // لينك الرسالة جاي من نص حد بعته، فمش كل scheme تتفتح: http وhttps بس.
    final Uri? uri = externalHttpUri(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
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
class _PreviewThumb extends StatefulWidget {
  const _PreviewThumb({required this.image});

  final String image;

  @override
  State<_PreviewThumb> createState() => _PreviewThumbState();
}

class _PreviewThumbState extends State<_PreviewThumb> {
  // القرار بيتاخد من غير await: الفحص غير المتزامن كان بيخلي المصغّرة
  // تظهر متأخرة بعد ما الكارت اترسم، فالكارت كان بيترف.
  @override
  Widget build(BuildContext context) {
    if (!MediaDownloadPreferences.instance.allowsKind(MediaKind.images)) {
      return const SizedBox.shrink();
    }
    // صورة المعاينة بتيجي من الموقع نفسه (og:image) وغالبًا 1200×630 أو
    // أكبر: من غير cacheWidth بتتفك بأبعادها الأصلية عشان تتعرض في شريط
    // ارتفاعه 110. العرض المتاح هو اللي بيتعرض بيه، فبنفك عليه بالبكسل.
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double? available =
            constraints.maxWidth.isFinite ? constraints.maxWidth : null;
        return Image.network(
          widget.image,
          height: 110,
          width: double.infinity,
          fit: BoxFit.cover,
          // عرض بس: الصورة بتتقص بـcover، فحصر الارتفاع كمان بيصغّر الفك
          // ويخلّي الصورة تتمدّد بعد كده.
          cacheWidth: decodeCachePixels(context, available),
          // نفس الصورة بتتبني تاني مع كل إعادة رسم للمعاينة: من غير ده
          // بتفضى وتنزل من جديد.
          gaplessPlayback: true,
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
