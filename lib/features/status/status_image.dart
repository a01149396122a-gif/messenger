import 'package:flutter/material.dart';

import '../../data/status_media.dart';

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
