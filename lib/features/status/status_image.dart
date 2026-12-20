import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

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
    _future = _media.readUrl(widget.path);
  }

  @override
  void didUpdateWidget(StatusImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _future = _media.readUrl(widget.path);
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
              const Center(child: Icon(Icons.broken_image_outlined));
        }
        return Image.network(
          url,
          fit: widget.fit,
          errorBuilder: (context, error, stack) =>
              widget.errorWidget ??
              const Center(child: Icon(Icons.broken_image_outlined)),
        );
      },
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
      return const Center(
        child: Icon(Icons.videocam_off_outlined, color: statusMatWhite70),
      );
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
    return Center(
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: VideoPlayer(controller),
      ),
    );
  }
}
