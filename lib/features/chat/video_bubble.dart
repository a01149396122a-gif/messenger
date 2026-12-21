// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـ material_ui
// مش جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../data/models/message.dart';
import '../../widgets/video_surface.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import 'cached_media_image.dart';

/// مشغل الفيديو النشط — واحد بس في الوقت نفسه.
///
/// لما المستخدم يدوس على فيديو تاني، الفيديو الأول بيقف ويتشال من الذاكرة
/// (مش بس بيتوقف: المتحكم بيتعمل له dispose، فالجهاز مش بيفضل ماسك ديكودر
/// مش مستخدم). وقفل الشات بينضّف الكل.
class VideoPlayback {
  VideoPlayback._();

  static final VideoPlayback instance = VideoPlayback._();

  /// الـ id بتاع الرسالة اللي بتتشغل دلوقتي، أو null.
  final ValueNotifier<String?> active = ValueNotifier<String?>(null);

  void play(String messageId) {
    if (active.value != messageId) active.value = messageId;
  }

  void stop(String messageId) {
    if (active.value == messageId) active.value = null;
  }

  void stopAll() {
    active.value = null;
  }
}

/// فقاعة فيديو: صورة مصغرة قبل التشغيل، ومشغل جوه الشات بعده.
///
/// الصورة المصغرة ملف منفصل اترفع مع الفيديو، فبتظهر فورًا من الكاش من غير
/// ما الفيديو نفسه ينزل. أول ما المستخدم يدوس، الفيديو بيتنزّل بتيار على
/// القرص (كاش الميديا) وبعدين بيتشغل من الملف — يعني إعادة التشغيل بعد كده
/// من غير نت.
class VideoBubble extends StatefulWidget {
  const VideoBubble({
    super.key,
    required this.message,
    this.maxWidth = 220,
  });

  final ChatMessage message;
  final double maxWidth;

  @override
  State<VideoBubble> createState() => _VideoBubbleState();
}

class _VideoBubbleState extends State<VideoBubble> {
  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;
  bool _muted = false;
  String? _activeId;

  String get _id => widget.message.id;

  @override
  void initState() {
    super.initState();
    _activeId = VideoPlayback.instance.active.value;
    VideoPlayback.instance.active.addListener(_onActiveChanged);
    if (_activeId == _id) {
      unawaited(_start());
    }
  }

  @override
  void dispose() {
    VideoPlayback.instance.active.removeListener(_onActiveChanged);
    // الفقاعة خرجت من الشاشة (سكرول أو قفل الشات): الفيديو يقف، مش يفضل
    // شغال والجهاز ماسك ديكودر على فقاعة مش موجودة.
    VideoPlayback.instance.stop(_id);
    _disposeController();
    super.dispose();
  }

  void _onActiveChanged() {
    final active = VideoPlayback.instance.active.value;
    if (active == _activeId) return;
    _activeId = active;
    if (!mounted) return;
    if (active == _id) {
      unawaited(_start());
    } else {
      _disposeController();
      if (mounted) setState(() {});
    }
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onTick);
      unawaited(controller.dispose());
    }
    _loading = false;
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _start() async {
    if (_controller != null || _loading) return;
    final path = widget.message.attachmentPath;
    if (path == null || path.isEmpty) {
      setState(() => _failed = true);
      return;
    }
    setState(() {
      _loading = true;
      _failed = false;
    });
    // على الويب مفيش كاش على القرص: بنشغّل من لينك موقّع.
    if (kIsWeb) {
      final url = await MediaService.instance.signedUrl(path);
      if (!mounted || _activeId != _id) return;
      if (url == null || url.isEmpty) {
        setState(() {
          _loading = false;
          _failed = true;
        });
        return;
      }
      final controller = VideoPlayerController.networkUrl(Uri.parse(url));
      try {
        await controller.initialize();
        await controller.setLooping(false);
        await controller.setVolume(_muted ? 0 : 1);
        if (!mounted || _activeId != _id) {
          await controller.dispose();
          return;
        }
        controller.addListener(_onTick);
        setState(() {
          _controller = controller;
          _loading = false;
        });
        await controller.play();
      } catch (_) {
        if (_controller == controller) {
          _disposeController();
        } else {
          await controller.dispose();
        }
        if (!mounted || _activeId != _id) return;
        setState(() {
          _loading = false;
          _failed = true;
        });
      }
      return;
    }
    final file = await MediaCache.instance.getStreamed(path);
    if (!mounted) return;
    if (file == null || !await file.exists()) {
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }
    try {
      final controller = VideoPlayerController.file(file);
      await controller.initialize();
      if (!mounted || _activeId != _id) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(false);
      await controller.setVolume(_muted ? 0 : 1);
      controller.addListener(_onTick);
      setState(() {
        _controller = controller;
        _loading = false;
      });
      await controller.play();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _togglePlay() {
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isPlaying) {
      unawaited(controller.pause());
    } else {
      // خلص؟ نبدأ من الأول.
      if (controller.value.position >= controller.value.duration) {
        unawaited(controller.seekTo(Duration.zero));
      }
      unawaited(controller.play());
    }
    setState(() {});
  }

  void _toggleMute() {
    final controller = _controller;
    _muted = !_muted;
    if (controller != null) {
      unawaited(controller.setVolume(_muted ? 0 : 1));
    }
    setState(() {});
  }

  void _seekTo(double milliseconds) {
    final controller = _controller;
    if (controller == null) return;
    unawaited(
      controller.seekTo(Duration(milliseconds: milliseconds.round())), // design-lint: ok
    );
  }

  String _clock(Duration value) {
    final total = value.inSeconds;
    final minutes = (total ~/ 60).toString().padLeft(1, '0');
    final seconds = (total % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller != null && controller.value.isInitialized) {
      return _player(controller);
    }
    if (_loading) {
      return _frame(
        child: const Center(
          child: SizedBox(
            height: 26,
            width: 26,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_failed) {
      return _frame(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            Icon(Icons.videocam_off_outlined, size: 26, color: context.colors.textDisabled),
            const SizedBox(height: 4),
            Text(
              'الفيديو مش متاح دلوقتي',
              style: TextStyle(fontSize: 11, color: context.colors.textDisabled), // design-lint: ok
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: () {
                setState(() => _failed = false);
                unawaited(_start());
              },
              child: Text('جرّب تاني', style: TextStyle(fontSize: 11)), // design-lint: ok
            ),
          ],
        ),
      );
    }
    return _thumbnail();
  }

  Widget _frame({required Widget child}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: widget.maxWidth,
        height: widget.maxWidth * 9 / 16,
        color: context.colors.mediaScrim,
        child: child,
      ),
    );
  }

  Widget _thumbnail() {
    final thumb = widget.message.thumbnailPath;
    final seconds = widget.message.videoSeconds;
    return GestureDetector(
      onTap: () => VideoPlayback.instance.play(_id),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: widget.maxWidth,
          height: widget.maxWidth * 9 / 16,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (thumb != null && thumb.isNotEmpty)
                CachedMediaImage(
                  path: thumb,
                  fit: BoxFit.cover,
                  placeholder: Container(color: context.colors.mediaScrim),
                  errorWidget: Container(color: context.colors.mediaScrim),
                )
              else
                Container(color: context.colors.mediaScrim),
              Center(
                child: Container(
                  height: 44,
                  width: 44,
                  decoration: BoxDecoration(
                    color: context.colors.mediaScrim,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: context.colors.onMedia,
                    size: 28,
                  ),
                ),
              ),
              if (seconds > 0)
                PositionedDirectional(
                  bottom: 6,
                  end: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: context.colors.mediaScrim,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      _clock(Duration(seconds: seconds)), // design-lint: ok
                      style: TextStyle(fontSize: 11, color: context.colors.onMedia), // design-lint: ok
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _player(VideoPlayerController controller) {
    final value = controller.value;
    final durationMs = value.duration.inMilliseconds.toDouble();
    final positionMs = value.position.inMilliseconds
        .clamp(0, value.duration.inMilliseconds)
        .toDouble();
    // فيديو طويل (بورتريه) ما يبقاش ٣٩٠ بكسل طول: بنحدد أقصى طول ونحسب
    // العرض منه، عشان الصورة ما تتمطش.
    final ratio = value.aspectRatio == 0 ? 16 / 9 : value.aspectRatio;
    const maxHeight = 320.0;
    final width = maxHeight * ratio < widget.maxWidth
        ? maxHeight * ratio
        : widget.maxWidth;
    // على الويب مفيش قص: ClipRRect بيكسر مكان عنصر الفيديو (شوف VideoSurface).
    final content = SizedBox(
      width: width,
      child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (kIsWeb)
              // مقاس صريح ومفيش Stack: أي طبقة فوق عنصر الفيديو على الويب
              // مش بتترسم (العنصر فوق الكانفس)، فالأزرار في الشريط تحت.
              VideoSurface(
                controller: controller,
                width: width,
                height: width / ratio,
              )
            else
              GestureDetector(
                onTap: _togglePlay,
                child: AspectRatio(
                  aspectRatio: ratio,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      VideoPlayer(controller),
                      if (!value.isPlaying)
                        Center(
                          child: Container(
                            height: 44,
                            width: 44,
                            decoration: BoxDecoration(
                              color: context.colors.mediaScrim,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.play_arrow_rounded,
                              color: context.colors.onMedia,
                              size: 28,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            Container(
              color: context.colors.mediaScrim,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: <Widget>[
                  IconButton(
                    onPressed: _togglePlay,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    iconSize: 20,
                    color: context.colors.onMedia,
                    icon: Icon(
                      value.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                  ),
                  Expanded(
                    child: SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 2,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                        overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
                        activeTrackColor: context.colors.primary,
                        inactiveTrackColor: context.colors.onMedia.withValues(alpha: 0.24),
                        thumbColor: context.colors.primary,
                      ),
                      child: Slider(
                        min: 0,
                        max: durationMs <= 0 ? 1 : durationMs,
                        value: durationMs <= 0 ? 0 : positionMs,
                        onChanged: _seekTo,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: Text(
                      '${_clock(value.position)} / ${_clock(value.duration)}',
                      style: TextStyle(fontSize: 10, color: context.colors.onMedia.withValues(alpha: 0.7)), // design-lint: ok
                    ),
                  ),
                  IconButton(
                    onPressed: _toggleMute,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    iconSize: 18,
                    color: context.colors.onMedia,
                    tooltip: _muted ? 'تشغيل الصوت' : 'كتم الصوت',
                    icon: Icon(
                      _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                    ),
                  ),
                  IconButton(
                    onPressed: () => VideoPlayback.instance.stop(_id),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                    iconSize: 18,
                    color: context.colors.onMedia,
                    tooltip: 'قفل الفيديو',
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
    );
    if (kIsWeb) return content;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: content,
    );
  }
}
