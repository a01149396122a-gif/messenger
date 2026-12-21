import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../data/models/message.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/platform_view_slot.dart';
import '../../widgets/video_surface.dart';
import 'video_bubble.dart' show VideoPlayback;
import 'media_io_stub.dart'
    if (dart.library.html) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import '../../design/numerals.dart';

/// مشغّل فيديو كامل الشاشة.
///
/// ليه مش جوّه الفقاعة؟ لأن عنصر الفيديو على الويب (platform view) بيتحط في
/// الـDOM بإحداثيات مطلقة، وأي حاجة حواليه (قص، اسكرول، اتجاه RTL) بتعرّضه
/// للانزلاق. شاشة كاملة = حاوية واحدة كبيرة، مكانها ثابت، وأزرار واضحة.
/// كمان ده اللي المستخدم متعوّد عليه (واتساب/تليجرام): دوس على الفيديو
/// يفتح كبير.
Future<void> showVideoPlayer(BuildContext context, ChatMessage message) {
  return showAppDialog<void>(
    context: context,
    barrierColor: context.colors.chatCanvas,
    useSafeArea: false,
    builder: (_) => _VideoPlayerDialog(message: message),
  );
}

class _VideoPlayerDialog extends StatefulWidget {
  const _VideoPlayerDialog({required this.message});

  final ChatMessage message;

  @override
  State<_VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<_VideoPlayerDialog> {
  VideoPlayerController? _controller;
  bool _loading = true;
  bool _failed = false;
  bool _muted = false;

  /// الملف اللي الفيديو بيتشغّل منه على الجهاز، واللينك الموقّع على الويب.
  /// الحفظ والمشاركة بيستخدموا نفس الحاجة اللي اتشغّلت، مفيش تنزيل تاني.
  File? _file;
  String? _url;

  String get _id => widget.message.id;

  @override
  void initState() {
    super.initState();
    VideoPlayback.instance.play(_id);
    // الفقاعة بتوقف نفسها لما الشاشة الكاملة تفتح، وبتكمّل لما تتقفل.
    VideoPlayback.instance.expanded.value = _id;
    unawaited(_load());
  }

  @override
  void dispose() {
    if (VideoPlayback.instance.expanded.value == _id) {
      VideoPlayback.instance.expanded.value = null;
    }
    VideoPlayback.instance.stop(_id);
    _disposeController();
    super.dispose();
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onTick);
      unawaited(controller.dispose());
    }
  }

  void _onTick() {
    if (mounted) setState(() {});
  }

  Future<void> _load() async {
    final path = widget.message.attachmentPath;
    if (path == null || path.isEmpty) {
      setState(() {
        _loading = false;
        _failed = true;
      });
      return;
    }
    if (mounted) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      final VideoPlayerController controller;
      if (kIsWeb) {
        // الويب: مفيش كاش على القرص، بنشغّل من لينك موقّع.
        final url = await MediaService.instance.signedUrl(path);
        if (url == null || url.isEmpty) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _failed = true;
          });
          return;
        }
        _url = url;
        controller = VideoPlayerController.networkUrl(Uri.parse(url));
      } else {
        final file = await MediaCache.instance.getStreamed(path);
        if (file == null || !await file.exists()) {
          if (!mounted) return;
          setState(() {
            _loading = false;
            _failed = true;
          });
          return;
        }
        _file = file;
        controller = VideoPlayerController.file(file);
      }
      await controller.initialize();
      await controller.setLooping(false);
      await controller.setVolume(_muted ? 0 : 1);
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onTick);
      setState(() {
        _controller = controller;
        _loading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => pinPlatformViewSlot());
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
      if (controller.value.position >= controller.value.duration) {
        unawaited(controller.seekTo(Duration.zero));
      }
      unawaited(controller.play());
    }
    setState(() {});
  }

  void _toggleMute() {
    _muted = !_muted;
    final controller = _controller;
    if (controller != null) {
      unawaited(controller.setVolume(_muted ? 0 : 1));
    }
    setState(() {});
  }

  String _clock(Duration value) {
    final total = value.inSeconds;
    final minutes = (total ~/ 60).toString();
    final seconds = (total % 60).toString().padLeft(2, '0');
    return Ar.digits('$minutes:$seconds');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Esc على الويب بيقفل المشغّل زي زرار ✕ (الرجوع على أندرويد بيقفل
    // الحوار أصلًا).
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            Navigator.of(context).maybePop(),
      },
      child: Focus(
        autofocus: true,
        child: _shell(context, colors),
      ),
    );
  }

  Widget _shell(BuildContext context, AppColors colors) {
    return Material(
      color: colors.chatCanvas,
      child: Stack(
        children: <Widget>[
          // أي ضغطة بره عناصر التحكم بتقفل المشغّل.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).maybePop(),
              child: Center(child: _stage()),
            ),
          ),
          PositionedDirectional(
            top: 8,
            start: 8,
            child: SafeArea(
              child: IconButton(
                tooltip: 'قفل',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: Icon(Icons.close_rounded, color: colors.onMedia),
              ),
            ),
          ),
          PositionedDirectional(
            top: 8,
            end: 8,
            child: SafeArea(
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: 'مشاركة',
                    onPressed: _share,
                    icon: Icon(Icons.ios_share_rounded, color: colors.onMedia),
                  ),
                  IconButton(
                    tooltip: 'حفظ على الجهاز',
                    onPressed: _save,
                    icon: Icon(Icons.download_rounded, color: colors.onMedia),
                  ),
                ],
              ),
            ),
          ),
          if (_controller != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: SafeArea(top: false, child: _controls()),
            ),
        ],
      ),
    );
  }

  /// حفظ الفيديو على الجهاز.
  Future<void> _save() async {
    final ok = await media_io.saveMediaToDevice(
      url: kIsWeb ? _url : null,
      filePath: kIsWeb ? null : _file?.path,
      fileName: _fileName(),
    );
    if (!mounted || ok) return;
    _toast(kIsWeb
        ? 'مش قادر أنزّل الفيديو — جرّب تفتحه في تاب جديد'
        : 'مش قادر أحفظ الفيديو في المعرض');
  }

  /// مشاركة الفيديو عبر شيت النظام.
  Future<void> _share() async {
    final ok = await media_io.shareMedia(
      url: kIsWeb ? _url : null,
      filePath: kIsWeb ? null : _file?.path,
      fileName: _fileName(),
    );
    if (!mounted || ok) return;
    _toast(kIsWeb ? 'المتصفح ده مش بيدعم المشاركة' : 'مش قادر أشارك الفيديو');
  }

  String _fileName() {
    final path = widget.message.attachmentPath ?? '';
    final raw = path.split('/').last;
    if (raw.isEmpty) return 'video.mp4';
    return raw.contains('.') ? raw : '$raw.mp4';
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(text)));
  }

  Widget _stage() {
    final colors = context.colors;
    if (_failed) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.videocam_off_outlined, color: colors.onMediaDim, size: 40),
          const SizedBox(height: Space.u8),
          Text(
            'الفيديو مش متاح دلوقتي',
            style: TextStyle(color: colors.onMediaDim),
          ),
          const SizedBox(height: Space.u8),
          TextButton(
            onPressed: () => unawaited(_load()),
            child: Text('جرّب تاني', style: TextStyle(color: colors.onMedia)),
          ),
        ],
      );
    }
    final controller = _controller;
    if (controller == null || _loading) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          SizedBox(
            height: 32,
            width: 32,
            child: CircularProgressIndicator(strokeWidth: 2, color: colors.onMedia),
          ),
          const SizedBox(height: Space.u12),
          Text('بنجهّز الفيديو…', style: TextStyle(color: colors.onMediaDim)),
        ],
      );
    }
    final ratio = controller.value.aspectRatio == 0 ? 16 / 9 : controller.value.aspectRatio;
    return LayoutBuilder(
      builder: (context, constraints) {
        // بنسيب مساحة للتحكم تحت.
        final maxHeight = (constraints.maxHeight - 96).clamp(80.0, constraints.maxHeight);
        var width = constraints.maxWidth;
        var height = width / ratio;
        if (height > maxHeight) {
          height = maxHeight;
          width = height * ratio;
        }
        if (kIsWeb) {
          // الويب: العنصر بياخد المساحة كلها وobject-fit: contain بيتولى
          // النسبة (بيتحط في platform_view_slot) — فمفيش قص ولا إزاحة.
          return SizedBox(
            width: constraints.maxWidth,
            height: maxHeight,
            child: VideoSurface(
              controller: controller,
              width: constraints.maxWidth,
              height: maxHeight,
            ),
          );
        }
        return VideoSurface(controller: controller, width: width, height: height);
      },
    );
  }

  Widget _controls() {
    final colors = context.colors;
    final controller = _controller!;
    final value = controller.value;
    final durationMs = value.duration.inMilliseconds.toDouble();
    final positionMs = value.position.inMilliseconds
        .clamp(0, value.duration.inMilliseconds)
        .toDouble();
    return Container(
      color: colors.mediaScrimStrong,
      padding: const EdgeInsets.symmetric(horizontal: Space.u8, vertical: Space.u4),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: _togglePlay,
            tooltip: value.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
            iconSize: 26,
            color: colors.onMedia,
            icon: Icon(
              value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                activeTrackColor: colors.primary,
                inactiveTrackColor: colors.onMediaSoft,
                thumbColor: colors.primary,
              ),
              child: Slider(
                min: 0,
                max: durationMs <= 0 ? 1 : durationMs,
                value: durationMs <= 0 ? 0 : positionMs,
                onChanged: (ms) =>
                    unawaited(controller.seekTo(Duration(milliseconds: ms.round()))),
              ),
            ),
          ),
          Text(
            '${_clock(value.position)} من ${_clock(value.duration)}',
            style: TextStyle(color: colors.onMediaDim, fontSize: 12), // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
          ),
          IconButton(
            onPressed: _toggleMute,
            iconSize: 20,
            color: colors.onMedia,
            tooltip: _muted ? 'تشغيل الصوت' : 'كتم الصوت',
            icon: Icon(_muted ? Icons.volume_off_rounded : Icons.volume_up_rounded),
          ),
        ],
      ),
    );
  }
}
