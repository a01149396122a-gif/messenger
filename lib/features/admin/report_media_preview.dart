import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../data/media_cache.dart';
import '../../data/media_failure.dart';
import '../../data/media_service.dart';
import '../../domain/models/content_report.dart';
import '../../domain/models/message.dart';
import '../../data/voice_service.dart';
import '../../theme/tokens.dart';
import '../chat/cached_media_image.dart';
import '../chat/chat_voice_bubble.dart' show formatVoiceDuration;
import '../chat/media_viewer.dart';
import '../chat/video_viewer_launch.dart';

/// معاينة المحتوى المبلَّغ عنه في شاشة مراجعة البلاغات.
///
/// قبل كده الشاشة كانت بتعرض `content` بس، فالبلاغ عن صورة أو فيديو أو
/// صوت أو ملصق كان بيطلع فاضي والمراجع مش قادر يحكم. دلوقتي كل نوع ليه
/// عرضه: صورة بمصغّرة تفتح بالحجم الكامل، فيديو بمصغّرة وزرار تشغيل، صوت
/// بزرار تشغيل والمدة، ملصق بصورته، و«المحتوى مش متاح» بصراحة لو الرسالة
/// اتحذفت أو الميديا اتشالت.
class ReportMediaPreview extends StatelessWidget {
  const ReportMediaPreview({
    super.key,
    required this.report,
    this.onNotice,
  });

  final ContentReport report;

  /// رسالة قصيرة للمستخدم (فشل تشغيل صوت مثلًا). الشاشة اللي بترسم
  /// المعاينة هي اللي بتعرضها.
  final ValueChanged<String>? onNotice;

  @override
  Widget build(BuildContext context) {
    final ReportMedia media = report.media;
    switch (media.kind) {
      case ReportMediaKind.text:
        if (media.caption.trim().isEmpty) return const SizedBox.shrink();
        return Text(
          '«${media.caption}»',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: context.texts.bodyMedium,
        );
      case ReportMediaKind.image:
        return _ImagePreview(media: media, report: report);
      case ReportMediaKind.sticker:
        return _StickerPreview(media: media);
      case ReportMediaKind.video:
        return _VideoPreview(media: media, report: report);
      case ReportMediaKind.voice:
        return _VoicePreview(media: media, onNotice: onNotice);
      case ReportMediaKind.file:
        return _FilePreview(media: media);
      case ReportMediaKind.unavailable:
        return ReportUnavailable(reason: media.reason);
    }
  }
}

/// «المحتوى مش متاح» + السبب — بتتعرض بدل المربع الفاضي.
class ReportUnavailable extends StatelessWidget {
  const ReportUnavailable({
    super.key,
    this.reason = '',
    this.title = 'المحتوى مش متاح',
    this.onRetry,
  });

  final String reason;

  /// العنوان — بيتغيّر حسب سبب الفشل (صلاحية / شبكة / ملف تلف).
  final String title;

  /// إعادة المحاولة لما تكون مفيدة (شبكة).
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u12, Space.u10, Space.u12, Space.u10),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r8),
        border: Border.all(color: context.colors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(Icons.hide_image_outlined,
              size: Sizes.iconSm, color: context.colors.textSecondary),
          const SizedBox(width: Space.u8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(title, style: context.texts.bodyMedium),
                if (reason.isNotEmpty)
                  Text(
                    reason,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                if (onRetry != null)
                  TextButton(
                    onPressed: onRetry,
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(Sizes.touchTargetMin, Space.u32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('حاول تاني'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// حالة الميديا اللي لسه ما اتنزّلتش: نوعها وزرار «افحص المحتوى».
///
/// الفرق عن الفشل مقصود: «لسه ما نزّلناهوش» مش خطأ، والمستخدم (المراجع)
/// لازم يفرّق بينها وبين «مقدرتش أحمّله». التحميل بيحصل بالدوس بس — نفس
/// سلوك التطبيق كله (إعداد التحميل التلقائي بيتحكم).
class MediaNotLoaded extends StatelessWidget {
  const MediaNotLoaded({
    super.key,
    required this.label,
    required this.icon,
    required this.onLoad,
  });

  final String label;
  final IconData icon;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: Space.u108,
      height: Space.u108,
      padding: const EdgeInsetsDirectional.all(Space.u8),
      decoration: BoxDecoration(
        color: context.colors.card,
        borderRadius: BorderRadius.circular(Radii.r8),
        border: Border.all(color: context.colors.border),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, size: Sizes.iconMd, color: context.colors.textSecondary),
          const SizedBox(height: Space.u4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: context.texts.bodySmall
                ?.copyWith(color: context.colors.textSecondary),
          ),
          const SizedBox(height: Space.u4),
          TextButton(
            onPressed: onLoad,
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(Sizes.touchTargetMin, Space.u32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('افحص المحتوى'),
          ),
        ],
      ),
    );
  }
}

/// شكل الفشل حسب نوعه: صلاحية / شبكة / ملف تلف / مش موجود.
///
/// السبب الخام جاي من `MediaCache.lastFailureFor`، وبيتصنّف في
/// `media_failure.dart`. إعادة المحاولة بتتعرض للشبكة بس — «جرّب تاني»
/// على 403 بتوعد بحاجة مش هتحصل.
Widget _mediaFailure(
  BuildContext context,
  String? reason, {
  VoidCallback? onRetry,
}) {
  final MediaFailureKind kind = classifyMediaFailure(reason);
  return ReportUnavailable(
    title: mediaFailureLabel(kind),
    reason: mediaFailureHint(kind, reason),
    onRetry: mediaFailureRetryable(kind) ? onRetry : null,
  );
}

/// صورة: مصغّرة، والضغط بيفتحها بالحجم الكامل في العارض.
class _ImagePreview extends StatelessWidget {
  const _ImagePreview({required this.media, required this.report});

  final ReportMedia media;
  final ContentReport report;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        _tapToOpen(
          context,
          label: 'افتح الصورة بالحجم الكامل',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(Radii.r8),
            child: Stack(
              children: <Widget>[
                CachedMediaImage(
                  path: media.path!,
                  bucket: media.bucket,
                  width: Space.u108,
                  height: Space.u108,
                  semanticLabel: 'الصورة المبلَّغ عنها',
                  errorBuilder: (BuildContext context, String? reason) =>
                      _mediaFailure(context, reason),
                  tapToLoadBuilder:
                      (BuildContext context, VoidCallback load) =>
                          MediaNotLoaded(
                    label: 'صورة',
                    icon: Icons.image_outlined,
                    onLoad: load,
                  ),
                ),
                // علامة صغيرة إن الصورة تتفتح بالحجم الكامل.
                PositionedDirectional(
                  top: Space.u4,
                  end: Space.u4,
                  child: _scrim(
                    context,
                    Icon(Icons.open_in_full_rounded,
                        size: Sizes.iconSm, color: context.colors.onMedia),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (media.caption.trim().isNotEmpty) _caption(context, media.caption),
      ],
    );
  }

  Future<void> _open(BuildContext context) async {
    await Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        barrierColor: Colors.transparent, // design-lint: ok
        pageBuilder: (_, __, ___) => MediaViewer(
          items: <MediaViewerItem>[
            MediaViewerItem(
              path: media.path!,
              thumbPath: media.thumbPath,
              senderName: report.displayName,
            ),
          ],
          resolveUrl: kIsWeb ? MediaService.instance.signedUrl : null,
          chatTitle: report.kindLabel,
        ),
      ),
    );
  }

  Widget _tapToOpen(BuildContext context,
      {required String label, required Widget child}) {
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(_open(context)),
        child: child,
      ),
    );
  }
}

/// ملصق: صورة الملصق من باكت `stickers`.
class _StickerPreview extends StatelessWidget {
  const _StickerPreview({required this.media});

  final ReportMedia media;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: Space.u120,
      height: Space.u120,
      child: CachedMediaImage(
        path: media.path!,
        bucket: media.bucket ?? MediaCache.stickerBucket,
        width: Space.u120,
        height: Space.u120,
        fit: BoxFit.contain,
        semanticLabel: 'الملصق المبلَّغ عنه',
        errorBuilder: (BuildContext context, String? reason) =>
            _mediaFailure(context, reason),
        tapToLoadBuilder: (BuildContext context, VoidCallback load) =>
            MediaNotLoaded(
          label: 'ملصق',
          icon: Icons.emoji_emotions_outlined,
          onLoad: load,
        ),
      ),
    );
  }
}

/// فيديو: مصغّرة + زرار تشغيل، والضغط بيفتح المشغل الكامل.
class _VideoPreview extends StatelessWidget {
  const _VideoPreview({required this.media, required this.report});

  final ReportMedia media;
  final ContentReport report;

  /// الرسالة بشكل [ChatMessage] عشان المشغل الكامل يقرا منها المسار
  /// والمصغّرة والمدة (هو مكتوب على الرسايل أصلًا).
  ChatMessage get _message => ChatMessage(
        id: report.id,
        chatId: '',
        seq: 0,
        senderId: report.targetUserId ?? '',
        content: '',
        type: 'file',
        createdAt: report.createdAt,
        metadata: <String, dynamic>{
          'path': media.path,
          if (media.thumbPath != null) 'thumb': media.thumbPath,
          if (media.mime != null) 'mime': media.mime,
          if (media.durationMs > 0) 'duration_ms': media.durationMs,
        },
      );

  @override
  Widget build(BuildContext context) {
    final String? thumb = media.thumbPath;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          button: true,
          label: 'شغّل الفيديو',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(openVideoViewer(context, _message)),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(Radii.r8),
              child: SizedBox(
                width: Space.u140,
                height: Space.u88,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    if (thumb != null)
                      CachedMediaImage(
                        path: thumb,
                        bucket: media.bucket,
                        fit: BoxFit.cover,
                        semanticLabel: 'مصغّرة الفيديو',
                        errorBuilder: (BuildContext context, String? reason) =>
                            _mediaFailure(context, reason),
                        tapToLoadBuilder:
                            (BuildContext context, VoidCallback load) =>
                                MediaNotLoaded(
                          label: 'فيديو',
                          icon: Icons.videocam_outlined,
                          onLoad: load,
                        ),
                      )
                    else
                      ColoredBox(color: context.colors.card),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(Space.u8),
                        decoration: BoxDecoration(
                          color: context.colors.chatCanvas
                              .withValues(alpha: Opacities.a54),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.play_arrow_rounded,
                            size: Sizes.iconLg, color: context.colors.onMedia),
                      ),
                    ),
                    if (media.durationSeconds > 0)
                      PositionedDirectional(
                        bottom: Space.u6,
                        start: Space.u6,
                        child: _scrim(
                          context,
                          _duration(context, media.durationSeconds,
                              style: context.texts.labelSmall
                                  ?.copyWith(color: context.colors.onMedia)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (media.caption.trim().isNotEmpty) _caption(context, media.caption),
      ],
    );
  }
}

/// رسالة صوتية: زرار تشغيل/إيقاف والمدة.
class _VoicePreview extends StatefulWidget {
  const _VoicePreview({required this.media, this.onNotice});

  final ReportMedia media;
  final ValueChanged<String>? onNotice;

  @override
  State<_VoicePreview> createState() => _VoicePreviewState();
}

class _VoicePreviewState extends State<_VoicePreview> {
  bool _playing = false;
  bool _loading = false;
  StreamSubscription<PlayerState>? _stateSub;

  @override
  void initState() {
    super.initState();
    // لما الصوت يخلص الزرار يرجع لـ«شغّل».
    _stateSub = VoiceService.instance.playerState.listen((PlayerState state) {
      if (state.processingState == ProcessingState.completed && mounted) {
        setState(() => _playing = false);
      }
    });
  }

  @override
  void dispose() {
    unawaited(_stateSub?.cancel());
    if (_playing) unawaited(VoiceService.instance.stopPlayback());
    super.dispose();
  }

  Future<void> _toggle() async {
    final String path = widget.media.path!;
    if (_playing) {
      await VoiceService.instance.stopPlayback();
      if (mounted) setState(() => _playing = false);
      return;
    }
    setState(() => _loading = true);
    File? file;
    try {
      file = await MediaCache.instance.get(path);
    } catch (_) {
      file = null;
    }
    String? url = file?.path;
    if (url == null && kIsWeb) {
      final String? signed = await MediaService.instance.signedUrl(path);
      if (signed != null && signed.isNotEmpty) url = signed;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (url == null) {
      widget.onNotice?.call('الملف الصوتي مش موجود على السيرفر');
      return;
    }
    final bool direct = kIsWeb && file == null;
    final bool started = direct
        ? await VoiceService.instance.play(url)
        : await VoiceService.instance.playFile(url);
    if (!mounted) return;
    if (!started) {
      widget.onNotice?.call('الرسالة الصوتية مش بتشتغل على الجهاز ده');
      return;
    }
    setState(() => _playing = true);
  }

  @override
  Widget build(BuildContext context) {
    final int seconds = widget.media.durationSeconds;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        IconButton.filledTonal(
          onPressed: _loading ? null : () => unawaited(_toggle()),
          tooltip: _playing ? 'إيقاف' : 'تشغيل الرسالة الصوتية',
          iconSize: Sizes.iconLg,
          visualDensity: VisualDensity.compact,
          style: IconButton.styleFrom(
            minimumSize: Size.square(Sizes.touchTargetMin),
            padding: EdgeInsets.zero,
          ),
          icon: _loading
              ? const SizedBox.square(
                  dimension: Space.u18,
                  child: CircularProgressIndicator(
                      strokeWidth: Sizes.spinnerStroke),
                )
              : Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
        ),
        const SizedBox(width: Space.u8),
        seconds > 0
            ? _duration(context, seconds, style: context.texts.bodyMedium)
            : Text('رسالة صوتية', style: context.texts.bodyMedium),
      ],
    );
  }
}

/// مرفق مش صورة/فيديو/صوت (مستند مثلًا): أيقونة ونوعه.
class _FilePreview extends StatelessWidget {
  const _FilePreview({required this.media});

  final ReportMedia media;

  @override
  Widget build(BuildContext context) {
    final String kind = (media.mime ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.insert_drive_file_outlined,
                size: Sizes.iconSm, color: context.colors.textSecondary),
            const SizedBox(width: Space.u8),
            Text(
              kind.isEmpty ? 'ملف مرفق' : 'ملف مرفق · $kind',
              style: context.texts.bodyMedium,
            ),
          ],
        ),
        if (media.caption.trim().isNotEmpty) _caption(context, media.caption),
      ],
    );
  }
}

/// مدة بصيغة `٠:٠٧` في اتجاه LTR — من غير كده الـbidi بيقلب النقطتين
/// والأرقام في السياق العربي وبتتقرأ غلط.
Widget _duration(BuildContext context, int seconds, {TextStyle? style}) =>
    Directionality(
      textDirection: TextDirection.ltr,
      child: Text(formatVoiceDuration(seconds), style: style),
    );

/// خلفية غامقة صغيرة (شارة فوق الصورة/الفيديو) عشان النص يبان على أي صورة.
Widget _scrim(BuildContext context, Widget child) => Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u6, Space.u2, Space.u6, Space.u2),
      decoration: BoxDecoration(
        color: context.colors.chatCanvas.withValues(alpha: Opacities.a54),
        borderRadius: BorderRadius.circular(Radii.r4),
      ),
      child: child,
    );

/// الكابشن تحت الصورة/الفيديو — نفس ستايل نص البلاغ.
Widget _caption(BuildContext context, String caption) => Padding(
      padding: const EdgeInsetsDirectional.only(top: Space.u4),
      child: Text(
        '«$caption»',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: context.texts.bodyMedium,
      ),
    );
