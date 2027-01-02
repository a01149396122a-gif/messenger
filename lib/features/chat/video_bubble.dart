import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../data/auto_download_settings.dart';
import '../../data/media_cache.dart';
import '../../data/media_download_preferences.dart';
import '../../data/media_service.dart';
import '../../domain/models/message.dart';
import '../../data/offline_error.dart';
import '../../data/video_backfill.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/platform_view_slot.dart';
import '../../design/widgets/video_surface.dart';
import 'cached_media_image.dart';
import 'video_viewer_launch.dart';
import '../../design/numerals.dart';
import '../../core/timeouts.dart';

/// مشغل الفيديو النشط — واحد بس في الوقت نفسه.
///
/// لما المستخدم يشغّل فيديو تاني، الأول بيقف ويتشال من الذاكرة (المتحكم
/// بيتعمله dispose، فالجهاز مش بيفضل ماسك ديكودر مش مستخدم). وقفل الشات
/// بينضّف الكل.
class VideoPlayback {
  VideoPlayback._();

  static final VideoPlayback instance = VideoPlayback._();

  /// الـ id بتاع الرسالة اللي بتتشغل دلوقتي، أو null.
  final ValueNotifier<String?> active = ValueNotifier<String?>(null);

  /// الـ id اللي فاتح مشغّل كامل الشاشة دلوقتي (أو null).
  ///
  /// الفقاعة بتوقف نفسها وقتها وبتكمّل من نفس اللحظة لما المشغل يتقفل —
  /// من غير كده كان بيبقى فيه صوتين شغالين في نفس الوقت.
  final ValueNotifier<String?> expanded = ValueNotifier<String?>(null);

  /// صوت مشغّل الفيديو جوه الشات. مكتوم من الأول: التشغيل التلقائي صامت،
  /// والصوت بيتفتح لما المستخدم يدوس (زي واتساب).
  final ValueNotifier<bool> muted = ValueNotifier<bool>(true);

  void play(String messageId) {
    if (active.value != messageId) active.value = messageId;
  }

  /// تشغيل تلقائي صامت: الفيديو اللي بان في الشاشة بيبدأ من غير صوت.
  void playMuted(String messageId) {
    muted.value = true;
    play(messageId);
  }

  void stop(String messageId) {
    if (active.value == messageId) active.value = null;
  }

  void stopAll() {
    active.value = null;
    muted.value = true;
  }
}

/// فقاعة فيديو: صورة مصغرة وشارة تشغيل، والضغط بيشغّل الفيديو **جوّه
/// الفقاعة**. زرار التوسيع في الركن بيفتح مشغّل كامل الشاشة.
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
    this.resolveMessage,
  });

  final ChatMessage message;
  final double maxWidth;

  /// بترجّع الرسالة كاملة من الداتابيز لو النسخة اللي في الواجهة ناقصة.
  ///
  /// الرسالة ممكن توصل من كاش قديم أو بث ناقص من غير `metadata`، والصف
  /// نفسه سليم. من غير ده الفقاعة بتقول «جرّب تاني» على فيديو شغال.
  final Future<ChatMessage?> Function()? resolveMessage;

  @override
  State<VideoBubble> createState() => _VideoBubbleState();
}

class _VideoBubbleState extends State<VideoBubble>
 {
  /// سقف انتظار تجهيز المشغل — زمن فريمات حقيقي، من غير أي Timer.
  ///
  /// من غير السقف ده، شبكة واقفة = سبينر بيلف للأبد. وبنقيسه بساعة
  /// ([Stopwatch]) على مؤقّت، مش بعدد فريمات، والمؤقّت بيتشال في
  /// [dispose] فما بيفضلش معلّق بعد إغلاق الشاشة.
  static const Duration _localFileTimeout =
      Duration(seconds: 60); // design-lint: ok (مهلة شبكة، مش حركة)

  bool _loadWatchdog = false;

  /// ساعة التحميل. [Stopwatch] مش ختم فريمات: العدّ بقى بمؤقّت، وختم
  /// الفريمات ما بيتحركش من غير إطارات.
  Stopwatch? _loadStartedAt;

  /// مؤقّت المراقبة. بيتشال في [dispose] عشان ما يفضلش معلّق بعد قفل الشاشة.
  Timer? _loadWatchdogTimer;

  /// مراقب التحميل: مؤقّت كل ٢٥٠ms، ولو عدّى السقف بيسيب حالة التحميل
  /// ويعرض «جرّب تاني».
  ///
  /// قبل كده كان بيعيد جدولة `addPostFrameCallback` كل إطار: ٦٠-١٢٠
  /// استدعاء في الثانية على فيديو بطيء، والواجهة ما بتنامش طول التحميل
  /// (بطارية وسخونة). المهلة ٦٠ ثانية، ف٤ فحوصات في الثانية كفاية.
  void _watchLoading() {
    if (_loadWatchdog) return;
    _loadWatchdog = true;
    final Stopwatch watch = _loadStartedAt ?? (Stopwatch()..start());
    _loadStartedAt = watch;
    void step() {
      if (!mounted) return;
      if (!_loading) {
        _loadWatchdog = false;
        _loadStartedAt = null;
        _loadWatchdogTimer?.cancel();
        _loadWatchdogTimer = null;
        return;
      }
      if (watch.elapsed >= _localFileTimeout) {
        _loadWatchdog = false;
        _loadStartedAt = null;
        _loadWatchdogTimer?.cancel();
        _loadWatchdogTimer = null;
        setState(() {
          _loading = false;
          _failed = true;
        });
        return;
      }
      _loadWatchdogTimer = Timer(Timeouts.retryBackoff, step);
    }

    _loadWatchdogTimer?.cancel();
      _loadWatchdogTimer = Timer(Timeouts.retryBackoff, step);
  }

  VideoPlayerController? _controller;
  bool _loading = false;
  bool _failed = false;

  /// نسبة تنزيل الفيديو (٠‑١) وقت التحميل، أو null قبل أول بايت.
  /// نسبة حقيقية مش سبينر: المستخدم عارف هو مستني إيه وقد إيه فاضل.
  double? _progress;

  /// سبب الفشل — عشان الفقاعة تقول للمستخدم هو بيحصل إيه بدل «فشل» مبهمة.
  VideoFailureReason _failure = VideoFailureReason.unknown;
  bool _muted = false;
  bool _resumeAfterExpand = false;
  bool _mutedBeforeExpand = false;
  String? _activeId;
  ChatMessage? _repaired;
  bool _repairTried = false;
  VideoBackfill? _backfill;
  bool _backfillTried = false;
  bool _backfillLoading = false;

  /// الرسالة اللي بنعرضها: الأصل، أو النسخة الكاملة من الداتابيز لو
  /// الأصل كان ناقص.
  ChatMessage get _msg => _repaired ?? widget.message;

  String get _id => widget.message.id;

  @override
  void initState() {
    super.initState();
    _activeId = VideoPlayback.instance.active.value;
    VideoPlayback.instance.active.addListener(_onActiveChanged);
    VideoPlayback.instance.expanded.addListener(_onExpandedChanged);
    VideoPlayback.instance.muted.addListener(_onMutedChanged);
    if (_activeId == _id) unawaited(_start());
    // مسار ناقص أو مصغرة ناقصة (نسخة كاش قديمة): بنقرا الصف مرة واحدة
    // وقت العرض نفسه، مش بس عند فتح الشات — عشان الفقاعة تتصلّح من أول
    // فتح من غير ما نستنى reload.
    if (_msg.attachmentPath == null || (_msg.thumbnailPath ?? '').isEmpty) {
      unawaited(_repair());
    }
    if ((_msg.thumbnailPath ?? '').isEmpty) unawaited(_backfillThumb());
  }

  @override
  void dispose() {
    _loadWatchdogTimer?.cancel();
    _loadWatchdogTimer = null;
    VideoPlayback.instance.active.removeListener(_onActiveChanged);
    VideoPlayback.instance.expanded.removeListener(_onExpandedChanged);
    VideoPlayback.instance.muted.removeListener(_onMutedChanged);
    // الفقاعة خرجت من الشاشة (سكرول أو قفل الشات): الفيديو يقف — بس بعد
    // ما الفريم يخلص. `stop` بينادي listeners المشغّل المشترك، والفقاعات
    // التانية بترد بـsetState؛ ووقت dispose الشجرة بتكون مقفولة، فبيرمي
    // «setState() or markNeedsBuild() called when widget tree was locked».
    // ده كان بيحصل فعليًا: فقاعة شغّالة تخرج وسيبها فقاعة تانية على الشاشة.
    final String stoppedId = _id;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => VideoPlayback.instance.stop(stoppedId),
    );
    _disposeController();
    super.dispose();
  }

  /// بتحاول تجيب مسار المرفق من الصف الحقيقي في الداتابيز.
  Future<void> _repair() async {
    final resolve = widget.resolveMessage;
    if (resolve == null || _repairTried) return;
    _repairTried = true;
    final full = await resolve();
    if (!mounted || full == null || full.attachmentPath == null) return;
    // لو مفيش جديد فعلًا، ما نعملش setState على الفاضي.
    if ((full.thumbnailPath ?? '').isEmpty &&
        (_msg.thumbnailPath ?? '').isEmpty &&
        full.videoDurationMs <= _msg.videoDurationMs) {
      return;
    }
    setState(() => _repaired = full);
    // لو المستخدم كان داس تشغيل والفيديو فشل، بنجرّب تاني بالمسار الصح.
    if (_failed) {
      setState(() => _failed = false);
      unawaited(_start());
    }
  }

  /// الرسالة قديمة ومصغرتها ما اتولدتش وقت الرفع: بنطلّع الفريم والمدة من
  /// الفيديو نفسه مرة واحدة، ونعرضهم من الذاكرة (مفيش كتابة في الداتابيز).
  Future<void> _backfillThumb() async {
    if (_backfillTried) return;
    _backfillTried = true;
    final path = _msg.attachmentPath;
    if (path == null || path.isEmpty) return;
    // المصغرة بتتعمل من الفيديو نفسه، يعني تنزيل كامل من غير ما المستخدم
    // يدوس. لو «الفيديو» مقفول في التنزيل التلقائي، بنسيب الفقاعة بمربع
    // وشارة تشغيل، والفيديو بيتنزّل لما يدوس تشغيل (ده إذن صريح).
    if (!await MediaDownloadPreferences.instance.permits(MediaKind.video)) {
      return;
    }
    if (!mounted) return;
    // مؤشر من أول لحظة: التنزيل والفحص بياخدوا ثواني، ومن غير مؤشر الفقاعة
    // بتبان كأن التطبيق واقف.
    setState(() => _backfillLoading = true);
    final result = await VideoBackfillService.instance.forPath(
      path,
      sizeBytes: _msg.attachmentSize,
    );
    if (!mounted) return;
    setState(() {
      _backfillLoading = false;
      if (result != null && !result.isEmpty) _backfill = result;
    });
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

  /// المشغّل الكامل اتفتح على نفس الفيديو: نوقف الفقاعة **ونكتمها** (عشان
  /// يبقى مستحيل يطلع صوتين)، ونرجّع الحالة زي ما كانت لما يتقفل.
  void _onExpandedChanged() {
    final controller = _controller;
    if (controller == null) return;
    if (VideoPlayback.instance.expanded.value == _id) {
      _resumeAfterExpand = controller.value.isPlaying;
      _mutedBeforeExpand = _muted || controller.value.volume == 0;
      unawaited(controller.pause());
      unawaited(controller.setVolume(0));
    } else {
      if (!_mutedBeforeExpand) unawaited(controller.setVolume(1));
      if (_resumeAfterExpand) {
        _resumeAfterExpand = false;
        unawaited(controller.play());
      }
    }
    if (mounted) setState(() {});
  }

  /// زرار الكتم بيغيّر الصوت على طول: نفس الحالة المشتركة اللي كل
  /// الفيديوهات في الشات بتقرا منها.
  void _onMutedChanged() {
    final bool muted = VideoPlayback.instance.muted.value;
    if (muted == _muted) return;
    _muted = muted;
    final VideoPlayerController? controller = _controller;
    if (controller != null) unawaited(controller.setVolume(muted ? 0 : 1));
    if (mounted) setState(() {});
  }

  void _disposeController() {
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    _loading = false;
  }

  Future<void> _start() async {
    if (_controller != null || _loading) return;
    var path = _msg.attachmentPath;
    if (path == null || path.isEmpty) {
      // الرسالة نفسها ناقصة: بنقرا الصف مرة واحدة قبل ما نقول «فشل».
      await _repair();
      if (!mounted) return;
      path = _msg.attachmentPath;
      if (path == null || path.isEmpty) {
        setState(() {
          _failed = true;
          _failure = VideoFailureReason.broken;
        });
        return;
      }
    }
    setState(() {
      _loading = true;
      _failed = false;
      _progress = null;
    });
    _watchLoading();
    // المشغّل اللي لسه ما اتسلّلمش للودجت: لو التهيئة فشلت لازم يتقفل،
    // وإلا الفيديو و الـplatform view بيفضلوا ماسكين موارد.
    VideoPlayerController? pending;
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
            _progress = null;
            _failure = VideoFailureReason.denied;
          });
          return;
        }
        controller = VideoPlayerController.networkUrl(Uri.parse(url));
      } else {
        final file = await MediaCache.instance.getStreamed(
          path,
          onProgress: (double value) {
            if (!mounted || !_loading) return;
            setState(() => _progress = value);
          },
        );
        if (file == null || !await file.exists()) {
          if (!mounted) return;
          // مش أي فشل تنزيل معناه «مفيش نت»: 403 و404 والملف اللي اتشال
          // من التخزين كانوا بيتقال عليهم «مفيش نت»، والمستخدم يدوس
          // «جرّب تاني» على الفاضي. السبب المسجّل في الكاش بيفرّق بينهم.
          final String? why = MediaCache.instance.lastFailureFor(path);
          setState(() {
            _loading = false;
            _failed = true;
            _progress = null;
            _failure = videoFailureFromDownload(why);
          });
          return;
        }
        controller = VideoPlayerController.file(file);
      }
      pending = controller;
      await controller.initialize();
      // فيديو قصير (أقل من ٦ ثواني) بيتشغّل في لوب زي GIF واتساب، من غير
      // زرار تشغيل ولا صوت.
      final Duration total = controller.value.duration;
      final bool shortLoop = total > Duration.zero &&
          total < const Duration(seconds: 6); // design-lint: ok (حد الفيديو القصير اللي بيتشغّل لوب، مش حركة)
      await controller.setLooping(shortLoop);
      _muted = VideoPlayback.instance.muted.value || shortLoop;
      await controller.setVolume(_muted ? 0 : 1);
      if (!mounted || _activeId != _id) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _loading = false;
      });
      // اتسلّم للودجت: من هنا المسؤولية عليه هو مش على الـcatch.
      pending = null;
      // على الويب بنثبّت مكان الـslot بعد ما العنصر يترسم.
      WidgetsBinding.instance.addPostFrameCallback((_) => pinPlatformViewSlot());
      if (VideoPlayback.instance.expanded.value == _id) {
        // الشاشة الكاملة مفتوحة على نفس الفيديو: الفقاعة تفضل ساكتة وواقفة.
        await controller.setVolume(0);
        await controller.pause();
        _resumeAfterExpand = true;
        return;
      }
      await controller.play();
    } catch (error) {
      // المشغّل اللي فشلت تهيئته بيتقفل هنا: مسار النجاح كان بيعمل
      // dispose في حالة القفل بس، والـcatch كان بيسيب الفيديو شغّال.
      final VideoPlayerController? leaked = pending;
      if (leaked != null) unawaited(leaked.dispose());
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
        _failure = videoFailureReason(error);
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

  void _retry() {
    _disposeController();
    setState(() => _failed = false);
    unawaited(_start());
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
    final width = widget.maxWidth;
    final height = width * 9 / 16;

    if (widget.message.mediaExpired) {
      return Container(
        width: width,
        padding: EdgeInsets.symmetric(
          horizontal: context.spacing.md,
          vertical: context.spacing.md,
        ),
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(context.radii.lg),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.videocam_off_outlined, size: 18, color: colors.textSecondary),
            SizedBox(width: context.spacing.sm),
            Flexible(
              child: Text(
                'الفيديو ده اتشال لتوفير المساحة',
                style: context.typography.meta.copyWith(color: colors.textSecondary),
              ),
            ),
          ],
        ),
      );
    }

    final controller = _controller;
    final Widget body;
    if (controller != null && controller.value.isInitialized) {
      // شريط التحكم والعدّاد بس هما اللي بيتبنوا مع كل نبضة من المشغل:
      // قبل كده كان setState بيعيد بناء الفقاعة كلها (سطح الفيديو + زرار
      // التكبير) مع كل نبضة أثناء التشغيل.
      body = ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (BuildContext context, _, Widget? __) =>
            _playing(controller, width),
      );
    } else if (_loading) {
      // بنجهّز المشغل: الفريم والشارة بيفضلوا زي ما هما، ودايرة تحميل
      // فوقهم — بدل ما المصغرة تختفي ويطلع نص.
      // passthrough مش expand: الفقاعة بتتبني جوه عمود بارتفاع غير محدود،
      // وexpand كان بيفرض ارتفاع لا نهائي على الطبقة اللي فوق المصغّرة.
      // التحميل بنسبة حقيقية: قبل أول بايت سبينر (مفيش نسبة نقولها)، وبعد
      // كده النسبة نفسها + شريط رفيع تحت الفريم — سبينر مالوش آخر مش
      // بيقول للمستخدم هو مستني قد إيه.
      body = Stack(
        fit: StackFit.passthrough,
        children: <Widget>[
          _idle(width, height),
          IgnorePointer(
            child: Container(
              color: colors.mediaScrimSoft,
              alignment: Alignment.center,
              child: _progress == null
                  ? SizedBox(
                      height: 26,
                      width: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.onMedia,
                      ),
                    )
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.u10,
                        vertical: Space.u4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.shadowColor.withValues(alpha: Opacities.a35),
                        borderRadius: BorderRadius.circular(Corners.medium),
                      ),
                      child: Text(
                        '${Ar.number((_progress! * 100).round())}٪',
                        style: context.typography.meta.copyWith(
                          color: colors.onMedia,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    ),
            ),
          ),
          if (_progress != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: LinearProgressIndicator(
                value: _progress,
                minHeight: 2, // design-lint: ok (شريط تقدم رفيع تحت الفريم)
                backgroundColor: colors.mediaScrimSoft,
                color: colors.onMedia,
              ),
            ),
        ],
      );
    } else if (_failed) {
      // فشل التحميل ليه سبب، والسبب بيقول للمستخدم يعمل إيه: النت ولا
      // الصلاحية ولا الملف نفسه. الزرار بيرجّع المحاولة من غير ما يقفل
      // الشات.
      body = _placeholder(
        width,
        height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.u12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              Icon(_failureIcon(_failure), size: 24, color: colors.onMediaDim),
              const SizedBox(height: Space.u4),
              Text(
                videoFailureText(_failure),
                textAlign: TextAlign.center,
                style: context.typography.meta.copyWith(color: colors.onMedia),
              ),
              TextButton(
                onPressed: _retry,
                style: TextButton.styleFrom(foregroundColor: colors.onMedia),
                child: const Text('حاول تاني'),
              ),
            ],
          ),
        ),
      );
    } else {
      body = _idle(width, height);
    }

    // على الويب مفيش قص: ClipRRect حوالين عنصر الفيديو بيكسر مكانه.
    if (kIsWeb) return body;
    return ClipRRect(
      borderRadius: BorderRadius.circular(Corners.medium),
      child: body,
    );
  }

  /// بديل الفقاعة لما مفيش مصغرة (أو فشلت): شغّل + المدة على خلفية الميديا.
  Widget _noThumbFallback(int seconds, {bool loading = false}) {
    final colors = context.colors;
    return Container(
      color: colors.mediaScrim,
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // بدج دائري واضح بدل أيقونة عايمة: على الويب (ومن غير مصغّرة)
          // الفقاعة كانت بتبان مربع فاضي.
          Container(
            width: context.sizes.touchTargetMin,
            height: context.sizes.touchTargetMin,
            decoration: BoxDecoration(
              color: colors.shadowColor.withValues(alpha: Opacities.a35),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              color: colors.onMedia,
              size: context.sizes.iconLg,
            ),
          ),
          if (loading)
            Padding(
              padding: const EdgeInsets.only(top: Space.u6),
              child: SizedBox(
                height: 16,
                width: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.onMedia,
                ),
              ),
            )
          else if (seconds > 0)
            Text(
              _clock(Duration(seconds: seconds)),
              // مدة الفيديو: أرقام بعرض ثابت عشان الشارة ما تتغيّرش عرضها.
              style: context.typography.meta.copyWith(
                color: colors.onMedia,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// صورة مصغرة + شارة تشغيل + المدة + زرار توسيع.
  ///
  /// لو مفيش مصغرة (رسالة قديمة اترفعت قبل ما المصغرة تتولد) بنعرض
  /// «شغّل + المدة» على خلفية الميديا — مش مربع أسود فاضي.
  Widget _idle(double width, double height) {
    final colors = context.colors;
    final thumb = _msg.thumbnailPath;
    final bytes = _backfill?.thumbnail;
    final seconds = _msg.videoSeconds > 0
        ? _msg.videoSeconds
        : (_backfill?.duration?.inSeconds ?? 0);
    final hasThumb = (thumb != null && thumb.isNotEmpty) || bytes != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => VideoPlayback.instance.play(_id),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (bytes != null)
              Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                // مصغّرة الفيديو بتتفك بأبعادها الأصلية لو مفيش cacheWidth
                // (فيديو ١٠٨٠p = ~٦ ميجا ذاكرة لخانة ٢٠٠dp)، فبنفكها بعرض
                // الخانة بالبكسل الفيزيائي.
                // الويب ماينفعش معاه cacheWidth: بيجبر فك الصورة بطريقة
                // مش مدعومة هناك. على الموبايل بنفكها بعرض الخانة بالبكسل.
                cacheWidth: kIsWeb
                    ? null
                    : (width * MediaQuery.devicePixelRatioOf(context)).round(),
                errorBuilder: (_, __, ___) => _noThumbFallback(seconds),
              )
            else if (hasThumb)
              CachedMediaImage(
                path: thumb!,
                fit: BoxFit.cover,
                // المصغّرة بتتنزّل عادي حتى لو التحميل التلقائي مقفول: هي
                // اللي بتخلي الفقاعة تبان في القايمة، والملف الكامل هو اللي
                // محتاج دوسة.
                alwaysLoad: true,
                // الصورة لسه بتتحمّل: نفس مؤشر التحميل، تحت شارة التشغيل
                // بالظبط، بدل مستطيل مسطّح فيه المدة بس.
                placeholder: Container(
                  color: colors.mediaScrimSoft,
                  alignment: const Alignment(0, 0.62),
                  child: SizedBox(
                    height: 16,
                    width: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onMedia,
                    ),
                  ),
                ),
                // مصغرة مش قادرة تتحمّل: بديل نظيف بدل مربع مسطّح فاضي.
                errorWidget: _noThumbFallback(seconds),
              )
            else
              _noThumbFallback(seconds, loading: _backfillLoading),
            if (hasThumb)
              Center(
                child: Container(
                  height: 44,
                  width: 44,
                  decoration: BoxDecoration(
                    color: colors.mediaScrimStrong,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: colors.onMedia,
                    size: 28,
                  ),
                ),
              ),
            if (seconds > 0 && hasThumb)
              PositionedDirectional(
                bottom: 6,
                start: 6,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.u6, vertical: Space.u2),
                  decoration: BoxDecoration(
                    color: colors.mediaScrimStrong,
                    borderRadius: BorderRadius.circular(Corners.small),
                  ),
                  child: Text(
                    _clock(Duration(seconds: seconds)),
                    style: context.typography.meta.copyWith(
                      color: colors.onMedia,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                ),
              ),
            PositionedDirectional(
              top: 4,
              end: 4,
              child: _expandButton(
                // الشيب يفضل في الكورنر بالظبط، والـ٤٨ بتتمدد جوّه الفيديو.
                alignment: AlignmentDirectional.topEnd,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// الفيديو شغال جوّه الفقاعة: الفيديو وأدواته فوقه.
  ///
  /// الأدوات **فوق الفيديو** في Stack وعلى حافته، مش تحته في عمود: مكانها
  /// محسوب من حدود الفيديو نفسه، فمابتزيدش ارتفاع الفقاعة، وبتفضل في نفس
  /// المكان لو الفيديو أطول أو أقصر. قبل كده (قياس بناء ٢٩٤) الفيديو كان
  /// ٢٢٠×١٦٥ وزرار الإغلاق ٤٨×٤٨ على بُعد ٢٣px تحت حافته.
  Widget _playing(VideoPlayerController controller, double width) {
    final colors = context.colors;
    final value = controller.value;
    final ratio = value.aspectRatio == 0 ? 16 / 9 : value.aspectRatio;
    const maxHeight = 320.0;
    final videoWidth = maxHeight * ratio < width ? maxHeight * ratio : width;
    final videoHeight = videoWidth / ratio;
    return SizedBox(
      width: videoWidth,
      height: videoHeight,
      child: Stack(
        children: <Widget>[
          // الفيديو بمقاس صريح (شوف VideoSurface): على الويب هو عنصر HTML
          // منفصل، والمقاس الصريح هو اللي بيثبّت مكانه ومقاسه.
          VideoSurface(
            controller: controller,
            width: videoWidth,
            height: videoHeight,
          ),
          if (!value.isPlaying)
            Center(
              child: Container(
                height: 44,
                width: 44,
                decoration: BoxDecoration(
                  color: colors.mediaScrim,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.play_arrow_rounded,
                  semanticLabel: 'تشغيل الفيديو',
                  color: colors.onMedia,
                  size: 28,
                ),
              ),
            ),
          // طبقة الضغط على الفيديو نفسه (تشغيل/إيقاف): فوق الصورة وتحت
          // الأدوات، فالأزرار بتاخد دوسها.
          Positioned.fill(
            child: GestureDetector(
              onTap: _togglePlay,
              behavior: HitTestBehavior.opaque,
            ),
          ),
          // الأدوات على الحافة السفلية جوه حدود الفيديو.
          PositionedDirectional(
            start: 0,
            end: 0,
            bottom: 0,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                _controlsBar(value),
                // شريط التقدم على الحافة نفسها: بيقول فاضل قد إيه من غير
                // ما ياخد مساحة.
                VideoProgressLine(
                  value: value.duration.inMilliseconds == 0
                      ? 0
                      : value.position.inMilliseconds /
                          value.duration.inMilliseconds,
                ),
              ],
            ),
          ),
          // الإغلاق والتكبير في الأركان: زرارين ٤٨ في شريط عرضه ٢٢٠ كانوا
          // بيسيبوا ٢٠px للوقت فيتكسّر على سبع سطور ويرفع ارتفاع الشريط.
          PositionedDirectional(
            top: Space.u4,
            start: Space.u4,
            child: _cornerButton(
              icon: Icons.close_rounded,
              tooltip: 'إغلاق',
              semanticLabel: 'إغلاق الفيديو',
              onPressed: () => VideoPlayback.instance.stop(_id),
            ),
          ),
          PositionedDirectional(
            top: Space.u4,
            end: Space.u4,
            child: _expandButton(alignment: AlignmentDirectional.topEnd),
          ),
        ],
      ),
    );
  }

  /// شريط أدوات الفيديو فوق صورته: تشغيل/إيقاف، الوقت، الصوت.
  ///
  /// الوقت سطر واحد: عرض الشريط هو عرض الفيديو (٢٢٠)، فاللي فاضل بعد
  /// الزرارين بيتقصّ بنقط بدل ما يلفّ ويكبّر الشريط.
  Widget _controlsBar(VideoPlayerValue value) {
    final colors = context.colors;
    return Container(
      // خلفية متدرّجة مش لون مسطّح: الشريط جوّه الفيديو، والتدرّج بيدوّب
      // حافته العلوية في الصورة (زي واتساب) بدل ما يبان شريط منفصل تحته.
      padding: const EdgeInsets.symmetric(horizontal: Space.u4),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: <Color>[colors.mediaScrimStrong, Colors.transparent],
        ),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            onPressed: _togglePlay,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: Sizes.touchTargetMin,
              minHeight: Sizes.touchTargetMin,
            ),
            iconSize: Sizes.iconMd,
            color: colors.onMedia,
            tooltip: value.isPlaying ? 'إيقاف' : 'تشغيل',
            icon: Icon(
              value.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
          ),
          Expanded(
            child: Text(
              '${_clock(value.position)} من ${_clock(value.duration)}',
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              // العدّاد بيتحرك كل ثانية أثناء التشغيل: أرقام بعرض ثابت عشان
              // الشريط ما يرجّعش ويتقدّم.
              style: context.typography.meta.copyWith(
                color: colors.onMediaDim,
                fontFeatures: const <FontFeature>[
                  FontFeature.tabularFigures(),
                ],
              ),
            ),
          ),
          IconButton(
            // الصوت حالة مشتركة: نفس الزرار بيشتغل على الفيديو اللي في
            // الشات من غير ما يفتح الشاشة الكبيرة.
            onPressed: () {
              VideoPlayback.instance.muted.value =
                  !VideoPlayback.instance.muted.value;
            },
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(
              minWidth: Sizes.touchTargetMin,
              minHeight: Sizes.touchTargetMin,
            ),
            iconSize: Sizes.iconSm,
            color: colors.onMedia,
            tooltip: _muted ? 'تشغيل الصوت' : 'كتم الصوت',
            icon: Icon(
              _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            ),
          ),
        ],
      ),
    );
  }

  /// زرار في ركن الفيديو (إغلاق): الشكل ١٦ جوه هدف لمس ٤٨ زي شيب التكبير
  /// بالظبط، بخلفية معتمة عشان يبان على فيديو فاتح.
  Widget _cornerButton({
    required IconData icon,
    required String tooltip,
    required String semanticLabel,
    required VoidCallback onPressed,
  }) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: semanticLabel,
      child: SizedBox(
        width: Sizes.touchTargetMin,
        height: Sizes.touchTargetMin,
        child: Align(
          alignment: AlignmentDirectional.topStart,
          child: Tooltip(
            message: tooltip,
            excludeFromSemantics: true,
            child: InkWell(
              onTap: onPressed,
              borderRadius: BorderRadius.circular(Corners.small),
              child: Container(
                padding: const EdgeInsets.all(Space.u4),
                decoration: BoxDecoration(
                  color: colors.mediaScrim,
                  borderRadius: BorderRadius.circular(Corners.small),
                ),
                child: Icon(icon, size: Sizes.iconXs, color: colors.onMedia),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// زرار «تكبير الفيديو».
  ///
  /// الشكل المرئي ٢٤×٢٤ (زي واتساب)، بس منطقة اللمس ٤٨×٤٨: الشيب نفسه
  /// بيتحط في كورنر الصندوق الكبير بـ[alignment]، فالزيادة بتتمدد جوّه
  /// الفيديو من غير ما الشكل يتحرك. قبل كده كان الهدف ٢٤×٢٤ — أصغر من
  /// الحد الأدنى للوصول (٤٨) بمرتين.
  Widget _expandButton({AlignmentGeometry alignment = Alignment.center}) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: 'تكبير الفيديو',
      child: SizedBox(
        width: Sizes.touchTargetMin,
        height: Sizes.touchTargetMin,
        child: Align(
          alignment: alignment,
          child: InkWell(
            // نفس مشغّل المعرض الكامل، ومن نفس اللحظة اللي وقف عندها
            // الفيديو هنا — مش مشغّل تاني بيبدأ من الأول.
            onTap: () => unawaited(openVideoViewer(
              context,
              _msg,
              position: _controller?.value.position,
            )),
            borderRadius: BorderRadius.circular(Corners.small),
            child: Container(
              padding: const EdgeInsets.all(Space.u4),
              decoration: BoxDecoration(
                color: colors.mediaScrim,
                borderRadius: BorderRadius.circular(Corners.small),
              ),
              child: Icon(
                Icons.open_in_full_rounded,
                size: 16,
                color: colors.onMedia,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _placeholder(double width, double height, {required Widget child}) {
    return SizedBox(
      width: width,
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(color: context.colors.mediaScrim),
        child: Center(child: child),
      ),
    );
  }
}
/// سبب فشل تشغيل فيديو في الشات.
enum VideoFailureReason {
  /// مفيش نت أو التنزيل وقف: الملف مش على الجهاز لسه.
  offline,

  /// مفيش صلاحية: اللينك الموقّع مش راجع، أو الحساب مش مسموح له.
  denied,

  /// الملف نفسه تلف أو صيغته مش مدعومة.
  broken,

  /// حاجة تانية مش معروفة.
  unknown,
}

/// تصنيف الخطأ اللي رجع من تجهيز المشغل.
VideoFailureReason videoFailureReason(Object error) {
  if (isOfflineError(error)) return VideoFailureReason.offline;
  final String text = error.toString().toLowerCase();
  if (text.contains('403') ||
      text.contains('401') ||
      text.contains('forbidden') ||
      text.contains('unauthorized') ||
      text.contains('permission')) {
    return VideoFailureReason.denied;
  }
  if (text.contains('format') ||
      text.contains('codec') ||
      text.contains('decode') ||
      text.contains('unrecognized') ||
      text.contains('corrupt')) {
    return VideoFailureReason.broken;
  }
  return VideoFailureReason.unknown;
}

/// سبب فشل تنزيل الفيديو من كاش الميديا.
///
/// [MediaCache.lastFailureFor] بيرجّع زي `http_404` أو
/// `signed_url_unavailable`. قبل كده الكود ما كانش بيقراه أصلاً، وكل
/// فشل — حتى الملف اللي اتشال من التخزين — كان بيطلع «مفيش نت».
VideoFailureReason videoFailureFromDownload(String? reason) {
  switch (reason) {
    case 'signed_url_unavailable':
    case 'http_401':
    case 'http_403':
      return VideoFailureReason.denied;
    case 'not_found':
    case 'http_404':
    case 'corrupt_webp':
    case 'range_not_satisfiable':
      return VideoFailureReason.broken;
    default:
      // شبكة وقعت، مهلة، 5xx: إعادة المحاولة معقولة.
      return VideoFailureReason.offline;
  }
}

/// السطر اللي بيقوله للمستخدم.
String videoFailureText(VideoFailureReason reason) {
  switch (reason) {
    case VideoFailureReason.offline:
      return 'مفيش نت — الفيديو محتاج يتنزّل الأول';
    case VideoFailureReason.denied:
      return 'مش مسموح تشغّل الفيديو ده';
    case VideoFailureReason.broken:
      return 'الملف تلف أو مش قابل للتشغيل';
    case VideoFailureReason.unknown:
      return 'مش قادر أشغّل الفيديو';
  }
}

IconData _failureIcon(VideoFailureReason reason) {
  switch (reason) {
    case VideoFailureReason.offline:
      return Icons.wifi_off_rounded;
    case VideoFailureReason.denied:
      return Icons.lock_outline;
    case VideoFailureReason.broken:
    case VideoFailureReason.unknown:
      return Icons.videocam_off_outlined;
  }
}

/// شريط تقدم ٢px تحت الفيديو.
///
/// الفقاعة مفيهاش شريط سحب (السحب في المشغل الكامل)، فالشريط ده مش بيكرر
/// معلومة: بيقول «فاضل قد إيه» من غير ما ياخد مساحة من الصورة.
class VideoProgressLine extends StatelessWidget {
  const VideoProgressLine({super.key, required this.value, this.height = 2});

  /// من ٠ لـ١.
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final double fraction = value.isNaN ? 0 : value.clamp(0.0, 1.0);
    return SizedBox(
      height: height,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return Stack(
            children: <Widget>[
              Container(color: context.colors.mediaScrim),
              Container(
                width: constraints.maxWidth * fraction,
                color: context.colors.accentGold,
              ),
            ],
          );
        },
      ),
    );
  }
}
