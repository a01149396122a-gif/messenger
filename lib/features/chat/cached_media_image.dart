import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../data/media_service.dart';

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

  /// على الويب مفيش قرص: بنجيب لينك موقّع ونعرض بـ Image.network.
  Future<String?>? _urlFuture;

  /// عدد مرات إعادة المحاولة بلينك جديد بعد فشل التحميل. اللينك الموقّع
  /// صلاحيته 900 ثانية، فلينك اتخزن في الصفحة بيموت والصورة تبقى مكسورة.
  int _retries = 0;

  /// فشل تحميل الصورة: بنطلب لينك جديد ونعيد المحاولة (مرتين بالكتير)
  /// بدل ما نعرض أيقونة مكسورة.
  void _retryWithFreshUrl() {
    if (_retries >= 2 || !mounted) return;
    _retries++;
    setState(() {
      _urlFuture = MediaService.instance.signedUrl(widget.path);
    });
  }

  void _load() {
    if (kIsWeb) {
      _urlFuture = MediaService.instance.signedUrl(widget.path);
    } else {
      _future = MediaCache.instance.get(widget.path, bucketId: widget.bucket);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CachedMediaImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path || oldWidget.bucket != widget.bucket) {
      _load();
    }
  }

  Widget _placeholder() =>
      widget.placeholder ??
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

  Widget _broken() =>
      widget.errorWidget ??
      SizedBox(
        width: widget.width,
        height: widget.height,
        child: const Center(child: Icon(Icons.broken_image_outlined)),
      );

  Widget _web() {
    return FutureBuilder<String?>(
      future: _urlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _placeholder();
        }
        final url = snapshot.data;
        if (url == null || url.isEmpty) return _broken();
        final image = Image.network(
          url,
          width: widget.width,
          height: widget.height,
          fit: widget.fit,
          // فشل تحميل (لينك مات/403): لينك جديد ومحاولة تانية.
          errorBuilder: (context, error, stack) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _retryWithFreshUrl();
            });
            return _placeholder();
          },
        );
        if (widget.onTap == null) return image;
        return GestureDetector(onTap: widget.onTap, child: image);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return _web();
    return FutureBuilder<File?>(
      future: _future,
      builder: (context, snapshot) {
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
