import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../data/media_download_preferences.dart';

/// صورة من كاش القرص.
///
/// أول مرة بتتنزّل، وبعدها بتفتح من الملف على الجهاز فورًا — حتى لو
/// التطبيق اتقفل وفتح، وحتى لو مفيش نت.
class CachedMediaImage extends StatefulWidget {
  const CachedMediaImage({
    super.key,
    required this.path,
    this.bucket,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.placeholder,
    this.errorWidget,
    this.onTap,
  });

  /// مسار الملف جوه باكت chat-media.
  final String path;

  /// الباكت لو معروف. null معناها: جرّب باكت المحادثات وبعده باكت
  /// الملصقات — الملصقات مسارها شكل مختلف بس نفس شكل الصورة.
  final String? bucket;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget? placeholder;
  final Widget? errorWidget;
  final VoidCallback? onTap;

  @override
  State<CachedMediaImage> createState() => _CachedMediaImageState();
}

class _CachedMediaImageState extends State<CachedMediaImage> {
  Future<File?>? _future;

  // Stickers are part of the existing sticker picker, not message attachments.
  Future<File?> _load({bool manual = false}) async {
    final path = widget.path;
    final bucket = widget.bucket;
    final cache = MediaCache.instance;
    if (!manual && bucket != MediaCache.stickerBucket) {
      final cached = await cache.lookup(path, bucketId: bucket);
      if (cached != null) return cached;
      if (!await MediaDownloadPreferences.instance.permitsPrefetch()) throw const _DownloadOnTap();
    }
    return cache.get(path, bucketId: bucket);
  }


  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  @override
  void didUpdateWidget(CachedMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.bucket != widget.bucket) {
      _future = _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.error is _DownloadOnTap) {
          return SizedBox(width: widget.width, height: widget.height ?? 92,
            child: Center(child: TextButton.icon(
              icon: const Icon(Icons.download_outlined), label: const Text('نزّل'),
              onPressed: () => setState(() => _future = _load(manual: true)),
            )),
          );
        }
        final file = snapshot.data;
        if (file == null) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return widget.placeholder ??
                SizedBox(
                  width: widget.width,
                  height: widget.height,
                  child: const Center(
                    child: SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                );
          }
          return widget.errorWidget ??
              SizedBox(
                width: widget.width,
                height: widget.height,
                child: const Center(child: Icon(Icons.broken_image_outlined)),
              );
        }
        final image = Image.file(
          file,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          // بنحدد أقصى عرض للفك عشان صورة 1080 ما تاخدش 30 ميجا في الذاكرة
          cacheWidth: widget.width == null ? null : (widget.width! * 3).round(),
          errorBuilder: (context, error, stack) =>
              widget.errorWidget ??
              SizedBox(
                width: widget.width,
                height: widget.height,
                child: const Center(child: Icon(Icons.broken_image_outlined)),
              ),
        );
        if (widget.onTap == null) return image;
        return GestureDetector(onTap: widget.onTap, child: image);
      },
    );
  }
}

class _DownloadOnTap implements Exception { const _DownloadOnTap(); }
