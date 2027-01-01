import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../design/widgets/video_surface.dart';

import '../../data/auto_download_settings.dart';
import '../../data/media_download_preferences.dart';
import '../../data/status_media.dart';
import '../../design/widgets/platform_view_slot.dart';
import '../../theme/status_tokens.dart';
import '../../theme/tokens.dart';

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
    this.onReady,
  });

  final String path;
  final BoxFit fit;
  final Widget? errorWidget;

  /// للاختبارات: بديل بدون شبكة.
  final StatusMedia? media;

  /// بيتنادى مرة واحدة أول ما أول فريم من الصورة يترسم.
  /// العارض بيستخدمه عشان مؤقت العرض ما يمشيش والصورة لسه بتحمّل.
  final VoidCallback? onReady;

  @override
  State<StatusImage> createState() => _StatusImageState();
}

class _StatusImageState extends State<StatusImage> {
  late Future<String?> _future;
  late final StatusMedia _media = widget.media ?? StatusMedia();

  /// آخر لينك اترسم: بيفضل معروض لحد ما اللينك الجديد يوصل.
  String? _shownUrl;

  bool _readyFired = false;

  void _fireReady() {
    if (_readyFired) return;
    _readyFired = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  /// التنزيل التلقائي للحالات بيتحكم فيه إعداد «الحالات» في البيانات
  /// والتخزين. مقفول افتراضيًا: بنعرض زر «نزّل» بدل ما نستهلك نت من
  /// غير إذن. (اختبارات بتمرّر [StatusImage.media] فمش محتاجة الشبكة.)
  bool _permitted = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_gate());
  }

  Future<void> _gate() async {
    if (widget.media != null) {
      if (mounted)
        setState(() {
          _permitted = true;
          _checked = true;
        });
      _load();
      return;
    }
    final ok =
        await MediaDownloadPreferences.instance.permits(MediaKind.statuses);
    if (!mounted) return;
    setState(() {
      _permitted = ok;
      _checked = true;
    });
    if (ok) _load();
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
      _readyFired = false;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (!_permitted) {
      return Center(
        child: TextButton.icon(
          onPressed: () {
            setState(() => _permitted = true);
            _load();
          },
          icon: const Icon(Icons.download_outlined, color: statusMatWhite),
          label: const Text(
            'نزّل',
            style: TextStyle(color: statusMatWhite, fontSize: statusFont14),
          ),
        ),
      );
    }
    return FutureBuilder<String?>(
      future: _future,
      builder: (context, snapshot) {
        final loaded = snapshot.data;
        if (loaded != null) _shownUrl = loaded;
        // اللينك الموقّع بيتغير كل ١٥ دقيقة: بنسيب الصورة اللي على الشاشة
        // لحد ما اللينك الجديد يوصل، بدل ما تختفي وتنزل من الأول.
        final url = loaded ??
            (snapshot.connectionState == ConnectionState.waiting
                ? _shownUrl
                : null);
        if (url == null) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            );
          }
          return widget.errorWidget ??
              StatusMediaError(onRetry: () => setState(_load));
        }
        return _network(context, url);
      },
    );
  }

  Widget _network(BuildContext context, String url) {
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
      gaplessPlayback: true,
      loadingBuilder: (context, child, progress) {
        if (progress == null) {
          _fireReady();
          return child;
        }
        return const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        );
      },
      errorBuilder: (context, error, stack) =>
          widget.errorWidget ?? StatusMediaError(onRetry: () => setState(_load)),
    );
  }

}

/// فيديو حالة من B2: بيجيب لينك القراءة ثم يشغّله، وبيوقف لما يتقفل.
/// صوت فيديو الحالة: ٠ على الويب (شرط التشغيل التلقائي في المتصفح) أو لما
/// المستخدم كاتم صاحب الحالة، و١ غير كده.
///
/// مفصولة عن المشغل عشان الاختبار يثبت القرار من غير فيديو ولا منصة.
@visibleForTesting
double statusVideoVolume({required bool web, required bool muted}) =>
    (web || muted) ? 0.0 : 1.0;

/// هل الفيديو يتشغّل مكتوم؟
///
/// على الويب بنبدأ مكتوم (المتصفح بيمنع الصوت قبل تفاعل)، والمستخدم بيفتحه
/// بزرار السماعة في العارض — من غير الزرار ده مكانش فيه أي طريقة يسمع
/// حالة فيديو على الويب. على أندرويد/آيفون الصوت شغال من الأول، والكتم
/// بس لما المستخدم كاتم صاحب الحالة.
@visibleForTesting
bool statusVideoMuted({
  required bool web,
  required bool authorMuted,
  required bool soundOn,
}) =>
    authorMuted || (web && !soundOn);

class StatusVideo extends StatefulWidget {
  const StatusVideo({
    super.key,
    required this.path,
    this.media,
    this.onReady,
    this.onDuration,
    this.play = true,
    this.muted = false,
  });

  final String path;

  /// كتم صوت فيديو الحالة.
  ///
  /// كان الصوت **مكتوم على كل المنصات دايمًا** (`setVolume(0)` من غير شرط)،
  /// فحالة فيديو بصوت كانت بتتفرج من غير صوت ومفيش أي زرار يشغّله.
  /// الكتم دلوقتي بيحصل لحاجتين بس: (١) على الويب، لأن المتصفح بيمنع
  /// التشغيل التلقائي بالصوت قبل أي تفاعل — والكتم هو اللي بيخلي الفيديو
  /// يشتغل أصلًا، (٢) لما المستخدم يكون كاتم صاحب الحالة (`_authorMuted`).
  final bool muted;
  final StatusMedia? media;

  /// false = فريم ثابت (مصغّر في الشريط) من غير تشغيل.
  final bool play;

  /// بيتنادى لما الفيديو يبقى جاهز (العارض بيستخدمه لضبط مدة العرض).
  final VoidCallback? onReady;

  /// المدة الحقيقية من المشغل بعد ما الفيديو يفتح. العارض بيستخدمها لما
  /// `duration_ms` مش موجود في الصف، عشان شريط التقدم يمشي مع الفيديو نفسه.
  final ValueChanged<Duration>? onDuration;

  @override
  State<StatusVideo> createState() => _StatusVideoState();
}

class _StatusVideoState extends State<StatusVideo> {
  late final StatusMedia _media = widget.media ?? StatusMedia();
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _needsTap = false;

  /// فيديو الحالة بيتنزّل عشان يتشغّل: بيحترم إعداد «الحالات» زي الصور.
  bool _permitted = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_gate());
  }

  Future<void> _gate() async {
    if (widget.media != null) {
      if (mounted) {
        setState(() {
          _permitted = true;
          _checked = true;
        });
      }
      unawaited(_load());
      return;
    }
    final ok =
        await MediaDownloadPreferences.instance.permits(MediaKind.statuses);
    if (!mounted) return;
    setState(() {
      _permitted = ok;
      _checked = true;
    });
    if (ok) unawaited(_load());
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
      // **مش بيلف**: العارض بيمشي على مدة الفيديو الحقيقية وبيعدّي للي بعده
      // لما الشريط يخلص. اللوب كان بيخلي الفيديو يرجع من الأول والشريط
      // مكمّل — يعني آخر جزء من الفيديو مبيتعرضش خالص.
      await controller.setLooping(false);
      if (widget.play) {
        await controller.setVolume(statusVideoVolume(
          web: kIsWeb,
          muted: widget.muted,
        ));
        if (kIsWeb) {
          // على الويب الكتم شرط للتشغيل التلقائي: المتصفح بيمنع الصوت قبل
          // أي تفاعل، فالفيديو كان بيقف على أول فريم.
          prepareVideoElementForAutoplay();
        }
        try {
          await controller.play();
        } catch (_) {
          // المتصفح رفض التشغيل التلقائي: بنعرض زر تشغيل بدل ما نعلّق.
          _needsTap = true;
        }
      } else {
        // مصغّر: فريم ثابت من غير تشغيل.
        await controller.pause();
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _controller = controller);
      final duration = controller.value.duration;
      if (duration.inMilliseconds > 0) widget.onDuration?.call(duration);
      widget.onReady?.call();
    } catch (_) {
      await controller.dispose();
      if (mounted) setState(() => _failed = true);
      // فشل الفتح = خلاص مفيش حاجة بنستناها: العارض لازم يبدأ مؤقته ويعرض
      // رسالة الخطأ، مش يفضل واقف على سبينر للأبد.
      widget.onReady?.call();
    }
  }

  @override
  void didUpdateWidget(StatusVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (controller == null) return;
    // زرار السماعة بيغيّر الكتم بعد ما الفيديو اشتغل. الصوت كان بيتظبط مرة
    // واحدة وقت التحميل، فالزرار كان هيبان شغال ومايعملش حاجة.
    if (widget.muted != oldWidget.muted) {
      unawaited(() async {
        try {
          await controller.setVolume(statusVideoVolume(
            web: kIsWeb,
            muted: widget.muted,
          ));
          if (!widget.muted) await controller.play();
        } catch (_) {
          // مشغل اتقفل في النص.
        }
      }());
    }
    // الضغط الطويل في العارض بيوقف الحالة: الفيديو لازم يوقف معاها،
    // وإلا شريط التقدم بيقف والفيديو بيكمّل لحد آخره.
    if (oldWidget.play == widget.play) return;
    unawaited(() async {
      try {
        if (widget.play) {
          await controller.play();
        } else {
          await controller.pause();
        }
      } catch (_) {
        // المتصفح ممكن يرفض التشغيل التلقائي؛ الحالة بتفضل زي ما هي.
      }
    }());
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (!_permitted) {
      return Center(
        child: TextButton.icon(
          onPressed: () {
            setState(() => _permitted = true);
            unawaited(_load());
          },
          icon: const Icon(Icons.download_outlined, color: statusMatWhite),
          label: const Text(
            'نزّل الفيديو',
            style: TextStyle(color: statusMatWhite, fontSize: statusFont14),
          ),
        ),
      );
    }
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
    // مفيش مقاس حقيقي = الفيديو ماتفتحش (أو لسه): من غير الحاجز ده كان
    // بيتحسب مربع 1:1 ويترسم شكل مضلّل مكان الفيديو.
    final size = controller.value.size;
    if (size.width <= 0 || size.height <= 0) {
      return const Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    // بنقرا المقاس من الـcontroller نفسه: الفيديو على الويب بيرجّع مقاس
    // مؤقت (480×640) قبل ما الميتاداتا تستقر، ولو اتقرا مرة واحدة بس وقت
    // أول build الصندوق بيفضل بالمقاس الغلط فيطلع الفيديو بحشو فوق وتحت.
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final size = value.size;
        if (size.width <= 0 || size.height <= 0) {
          return const Center(
            child: SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }
        final ratio = value.aspectRatio;
        return LayoutBuilder(
          builder: (context, constraints) {
            var width = constraints.maxWidth;
            var height = width / ratio;
            if (constraints.maxHeight.isFinite &&
                height > constraints.maxHeight) {
              height = constraints.maxHeight;
              width = height * ratio;
            }
            return Center(
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  VideoSurface(
                    controller: controller,
                    width: width,
                    height: height,
                  ),
                  if (_needsTap && widget.play)
                    GestureDetector(
                      onTap: () async {
                        await controller.setVolume(1);
                        await controller.play();
                        if (mounted) setState(() => _needsTap = false);
                      },
                      child: Semantics(
                        button: true,
                        label: 'تشغيل الفيديو',
                        child: Container(
                          width: 72,
                          height: 72,
                          decoration: const BoxDecoration(
                            color: statusInk73000000,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            size: 44,
                            color: statusMatWhite,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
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
            const SizedBox(height: Space.u8),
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
