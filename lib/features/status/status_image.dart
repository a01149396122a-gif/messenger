import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../widgets/video_surface.dart';

import '../../data/status_media.dart';
import 'status_tokens.dart';

/// صورة حالة من B2.
///
/// مفيش لينك مخزّن: بنسأل `media-read-url` كل مرة (اللينك بيموت بعد 15
/// دقيقة)، والدالة نفسها هي اللي بتقرر لو المشاهد مسموح يشوف الصورة.
class StatusImage extends StatefulWidget {
  const StatusImage({
    super.key,
    required this.path,
    this.fit = BoxFit.contain,
    this.errorWidget,
    this.media,
  });

  final String path;
  final BoxFit fit;
  final Widget? errorWidget;

  /// للاختبارات: بديل بدون شبكة.
  final StatusMedia? media;

  @override
  State<StatusImage> createState() => _StatusImageState();
}

class _StatusImageState extends State<StatusImage> {
  late Future<String?> _future;
  late final StatusMedia _media = widget.media ?? StatusMedia();

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = _media
        .readUrl(widget.path)
        .timeout(statusReadTimeout, onTimeout: () => null);
  }

  @override
  void didUpdateWidget(StatusImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final url = snapshot.data;
        if (url == null) {
          return widget.errorWidget ??
              StatusMediaError(onRetry: () => setState(_load));
        }
        // مش بنفك ترميز أكبر من الشاشة: صورة ضخمة كانت بتقفل الصفحة من غير
        // أي رسالة.
        final cacheWidth = (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round()
            .clamp(320, 2160);
        return Image.network(
          url,
          fit: widget.fit,
          cacheWidth: cacheWidth,
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
          errorBuilder: (context, error, stack) =>
              widget.errorWidget ??
              StatusMediaError(onRetry: () => setState(_load)),
        );
      },
    );
  }

  /// رسالة واضحة بدل شاشة سوداء: السبب + إعادة المحاولة.
  Widget _failure(BuildContext context, String message) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const Icon(Icons.broken_image_outlined, color: statusMatWhite70),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: statusMatWhite,
              fontSize: statusFont14,
            ),
          ),
          TextButton(
            onPressed: () => setState(_load),
            child: const Text(
              'جرّب تاني',
              style: TextStyle(fontSize: statusFont13),
            ),
          ),
        ],
      ),
    );
  }
}

/// فيديو حالة من B2: بيجيب لينك القراءة ثم يشغّله، وبيوقف لما يتقفل.
class StatusVideo extends StatefulWidget {
  const StatusVideo({
    super.key,
    required this.path,
    this.media,
    this.onReady,
  });

  final String path;
  final StatusMedia? media;

  /// بيتنادى لما الفيديو يبقى جاهز (العارض بيستخدمه لضبط مدة العرض).
  final VoidCallback? onReady;

  @override
  State<StatusVideo> createState() => _StatusVideoState();
}

class _StatusVideoState extends State<StatusVideo> {
  late final StatusMedia _media = widget.media ?? StatusMedia();
  VideoPlayerController? _controller;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final url = await _media.readUrl(widget.path);
    if (!mounted) return;
    if (url == null) {
      setState(() => _failed = true);
      return;
    }
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    try {
      await controller.initialize();
      await controller.setLooping(true);
      await controller.play();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      widget.onReady?.call();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return const StatusMediaError();
    }
    final controller = _controller;
    if (controller == null) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    // على الويب عنصر الفيديو بيتحط بمقاس صريح (شوف VideoSurface)، وعشان
    // كده بنحسب المقاس من المساحة المتاحة بدل AspectRatio.
    final ratio = controller.value.aspectRatio;
    return LayoutBuilder(
      builder: (context, constraints) {
        var width = constraints.maxWidth;
        var height = width / ratio;
        if (constraints.maxHeight.isFinite && height > constraints.maxHeight) {
          height = constraints.maxHeight;
          width = height * ratio;
        }
        return Center(
          child: VideoSurface(
            controller: controller,
            width: width,
            height: height,
          ),
        );
      },
    );
  }
}

/// رسالة موحّدة لما ميديا الحالة ما تفتحش: مربع معتم + أيقونة + نص واضح،
/// بدل شاشة سودة أو خلفية شفافة بتبيّن الشاشة اللي وراها.
class StatusMediaError extends StatelessWidget {
  const StatusMediaError({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: statusInkFF000000,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Icon(Icons.broken_image_outlined, color: statusMatWhite70),
            const SizedBox(height: 8),
            const Text(
              'مش قادر أحمّل الحالة',
              style: TextStyle(color: statusMatWhite, fontSize: statusFont14),
            ),
            if (onRetry != null)
              TextButton(
                onPressed: onRetry,
                child: const Text(
                  'جرّب تاني',
                  style: TextStyle(fontSize: statusFont13),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
