import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/video_probe.dart';
import '../../data/video_service.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';
import 'widgets/circle_action_button.dart';

/// معاينة قبل الإرسال — زي واتساب.
///
/// قبل كده أي صورة أو فيديو كان بيتبعت أول ما تختاره، من غير فرصة تشوفه
/// ولا تكتب عليه تعليق. الشاشة دي بتعرض الملف، وفيها خانة تعليق، وزرار
/// إرسال. بترجّع التعليق (ممكن يكون فاضي) عند الإرسال، وnull لو المستخدم
/// قفل الشاشة أو رجع.
class MediaPreviewScreen extends StatefulWidget {
  const MediaPreviewScreen({
    super.key,
    required this.preview,
    required this.name,
    required this.size,
    this.isVideo = false,
    this.onSend,
  });

  /// لو موجودة، الشاشة بتنفّذ الإرسال بنفسها وتفضل مفتوحة لحد ما يخلص،
  /// وبعدها بس بتقفل. من غيرها بترجّع التعليق زي الأول.
  final Future<void> Function(String caption, ValueNotifier<double> progress)?
  onSend;

  /// الصورة أو مصغّرة الفيديو أو أيقونة الملف — جاهزة من الشات.
  final Widget preview;

  /// اسم الملف اللي بيتعرض تحت المعاينة.
  final String name;

  /// الحجم بالبايت — بيتعرض للناس عشان تعرف هي بتبعت إيه.
  final int size;

  final bool isVideo;

  @override
  State<MediaPreviewScreen> createState() => _MediaPreviewScreenState();
}

class _MediaPreviewScreenState extends State<MediaPreviewScreen> {
  final TextEditingController _caption = TextEditingController();
  final ValueNotifier<double> _progress = ValueNotifier<double>(0);
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _caption.dispose();
    _progress.dispose();
    super.dispose();
  }

  /// تشخيص مؤقت: ٤ نسخ من نفس التلميح جنب بعض.
  Widget _hintDiag(AppChatColors c) {
    const TextStyle base = TextStyle(fontSize: 14);
    return Container(
      color: const Color(0xFF222222),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // (أ) لاتيني — يفصل الخط/الاتجاه عن الودجت.
          const Text('A: Add a comment', style: base),
          // (ب) عربي من غير ellipsis ولا maxLines.
          const Text('B: اكتب تعليق…', style: base, softWrap: true),
          // (ج) عربي في Text عادي جوه Container بعرض صريح.
          Container(
            width: double.infinity,
            color: const Color(0xFF333333),
            child: const Text('C: اكتب تعليق…', style: base),
          ),
          // (د) عرض الـconstraints اللي واصلة للنص نفسه.
          LayoutBuilder(
            builder: (BuildContext context, BoxConstraints cons) {
              debugPrint('HINTDIAG maxWidth=${cons.maxWidth}');
              return Text(
                'D: maxW=${cons.maxWidth.toStringAsFixed(1)}',
                style: base,
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    final caption = _caption.text.trim();
    final send = widget.onSend;
    // المسار القديم: الشاشة بترجّع التعليق والرفع بيحصل بره.
    if (send == null) {
      Navigator.of(context).pop<String>(caption);
      return;
    }
    if (_sending) return;
    _sending = true;
    _progress.value = 0;
    // الشاشة بتقفل فورًا زي واتساب: الرفع بيكمّل في المحادثة، والصورة
    // بتظهر هناك بنسبتها جوه الفقاعة. قبل كده المعاينة كانت تفضل مفتوحة
    // لحد ما الرفع يخلص (~١٠ ثواني) والمستخدم مش شايف المحادثة أصلًا،
    // فكان بيحس إن الصورة «اتأخرت» حتى بعد ما الرفع يخلص.
    // فشل الرفع بيظهر في شريط الرفع جوه المحادثة (وفيه «إعادة المحاولة»)،
    // فمفيش حاجة بتضيع لما الشاشة تقفل.
    Navigator.of(context).pop<String>();
    unawaited(send(caption, _progress).catchError((Object _) {}));
  }

  String get _sizeLabel {
    final bytes = widget.size;
    if (bytes <= 0) return '';
    if (bytes >= 1024 * 1024) {
      final mb = bytes / (1024 * 1024);
      return '${Ar.digits(mb.toStringAsFixed(mb >= 10 ? 0 : 1))} م.ب';
    }
    return '${Ar.number((bytes / 1024).round())} ك.ب';
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final meta = <String>[
      if (_sizeLabel.isNotEmpty) _sizeLabel,
      if (widget.isVideo) 'فيديو',
    ].join(' · ');
    return Scaffold(
      // خلفية داكنة زي العارض: الصورة هي الموضوع مش الواجهة.
      backgroundColor: c.mediaCanvas,
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Container(
              constraints: const BoxConstraints(
                minHeight: ChatHeaderMetrics.barHeight,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: Space.u12,
                vertical: Space.u8,
              ),
              child: Row(
                children: <Widget>[
                  IconButton(
                    tooltip: 'إلغاء',
                    onPressed: () => Navigator.of(context).pop<String>(),
                    icon: Icon(Icons.close_rounded, color: c.onMedia),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Text(
                          widget.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.typography.chatTitle.copyWith(
                            color: c.onMedia,
                          ),
                        ),
                        if (meta.isNotEmpty)
                          Text(
                            meta,
                            style: context.typography.meta.copyWith(
                              color: c.onMediaDim,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: context.spacing.sm),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    // المعاينة بتاخد المساحة الفاضلة بس: الصورة أطول من
                    // الشاشة (أو الكيبورد فتح) كانت بتطفح وبتطلّع شرايط
                    // الخطأ الصفرا في مسار إرسال الميديا.
                    Flexible(child: widget.preview),
                    // مؤشر الرفع جوه الشاشة: من غيره المستخدم بيقعد
                    // يستنى من غير أي إشارة ويفتكر إن الإرسال فشل.
                    if (_sending) ...<Widget>[
                      SizedBox(height: context.spacing.lg),
                      ValueListenableBuilder<double>(
                        valueListenable: _progress,
                        builder: (BuildContext context, double p, _) {
                          final int pct = (p * 100).round();
                          return Column(
                            children: <Widget>[
                              SizedBox(
                                width: Space.u140,
                                child: LinearProgressIndicator(
                                  value: p > 0 && p < 1 ? p : null,
                                  minHeight: Sizes.progressBarHeight,
                                  color: c.onMedia,
                                  backgroundColor: c.onMediaSoft,
                                ),
                              ),
                              SizedBox(height: context.spacing.xs),
                              Text(
                                p > 0 && p < 1
                                    ? 'بيتبعت… ${Ar.number(pct)}٪'
                                    : 'بيتبعت…',
                                style: context.typography.meta.copyWith(
                                  color: c.onMediaDim,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                    if (_error != null) ...<Widget>[
                      SizedBox(height: context.spacing.sm),
                      Text(
                        _error!,
                        style: context.typography.meta.copyWith(
                          color: c.dangerOnMedia,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            // ── تشخيص مؤقت لتلميح التعليق ──────────────────────────
            // بيتفعّل بـ`?hintdiag=1` على الويب بس. الغرض: نفصل عيب
            // الخط/الاتجاه عن عيب الودجت في جولة واحدة. يتشال بعد ما
            // نعرف السبب.
            if (Uri.base.queryParameters['hintdiag'] == '1') _hintDiag(c),
            Container(
              color: c.mediaScrimStrong,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.u12,
                vertical: Space.u10,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        minHeight: Sizes.touchTargetMin,
                      ),
                      // التلميح **مش** `hintText`: على الويب الحقل متعدد
                      // الأسطر بيرسم تلميح الـdecorator في صندوق ضيّق
                      // فبيطلع حرف واحد («أ») — اتأكد بالفحص على الباندل
                      // المنشور، وكل التلميحات اللي شغالة سطر واحد.
                      // بنرسمه إحنا فوق الحقل: نفس الشكل على الموبايل
                      // والويب، ومش معتمد على تخطيط الـdecorator.
                      // الـStack لازم ياخد عرض الحقل كامل: التلميح بيتحط
                      // `Positioned.fill` فبياخد نفس مقاس الـStack. بالوضع
                      // الافتراضي الـStack بياخد مقاس أكبر ولد (الـTextField
                      // الجوهري) فالتلميح بيتحصر في صندوق ضيّق ويطلع حرف
                      // واحد على الويب.
                      child: Stack(
                        fit: StackFit.passthrough,
                        children: <Widget>[
                          TextField(
                        controller: _caption,
                        minLines: 1,
                        maxLines: 4,
                        textAlign: TextAlign.right,
                        textInputAction: TextInputAction.newline,
                        style: context.typography.body.copyWith(
                          color: c.onMedia,
                        ),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: c.mediaScrim,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: Space.u16,
                            vertical: Space.u12,
                          ),
                          // مفيش حد رفيع حوالين الكابسولة: الفرق بين
                          // mediaScrim وmediaScrimStrong هو اللي بيرسمها.
                          enabledBorder: const OutlineInputBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(Radii.r24),
                            ),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(Radii.r24),
                            borderSide: BorderSide(
                              color: c.accentGold,
                              width: Sizes.focusBorderWidth,
                            ),
                          ),
                        ),
                          ),
                          Positioned.fill(
                            child: ValueListenableBuilder<TextEditingValue>(
                            valueListenable: _caption,
                            builder: (BuildContext context,
                                TextEditingValue value, Widget? _) {
                              if (value.text.isNotEmpty) {
                                return const SizedBox.shrink();
                              }
                              return IgnorePointer(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: Space.u16,
                                    vertical: Space.u12,
                                  ),
                                  child: Align(
                                    alignment:
                                        AlignmentDirectional.centerStart,
                                    child: Text(
                                      'اكتب تعليق…',
                                      maxLines: 1,
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.typography.body.copyWith(
                                        color: c.onMediaDim,
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: Space.u8),
                  // نفس زر المايك في الكومبوزر: دايرة مصمتة، أيقونة سودا،
                  // ونفس الحجم — الشاشة الواحدة ما يبقاش فيها تلات أشكال.
                  Tooltip(
                    message: 'إرسال',
                    // الاسم كان بيتحسب مرتين (تلميح + semantics) فقارئ الشاشة
                    // كان بيسمع «إرسال إرسال».
                    excludeFromSemantics: true,
                    child: ChatCircleAction(
                      onPressed: _sending ? null : _send,
                      semanticLabel: 'إرسال',
                      background: context.colors.accentGold,
                      shadow: context.shadows.floating,
                      child: _sending
                          ? SizedBox(
                              width: Sizes.iconMd,
                              height: Sizes.iconMd,
                              child: CircularProgressIndicator(
                                strokeWidth: Sizes.borderWidth,
                                color: context.colors.onAccentGold,
                              ),
                            )
                          : Icon(
                              Icons.send_rounded,
                              textDirection: TextDirection.rtl,
                              size: context.sizes.iconMd + Space.u2,
                              color: context.colors.onAccentGold,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// بيبني معاينة للصورة: من الذاكرة على الويب، ومن الملف على الموبايل.
/// أقصى عرض لفك ترميز صورة المعاينة قبل الإرسال.
const int previewDecodeWidth = 2560;

/// عرض فك الترميز للمعاينة: عرض الشاشة بالبكسل الفيزيائي.
///
/// الدالة دي بتتنادى من شاشة المحادثة (من غير BuildContext)، فبناخد المقاس
/// من أول view في الـPlatformDispatcher — ده نفس physicalSize اللي
/// MediaQuery بيبنيه منه. لو المقاس مش متاح (اختبارات) بنرجع للسقف القديم.
int previewDecodeWidthForScreen() {
  final views = WidgetsBinding.instance.platformDispatcher.views;
  if (views.isEmpty) return previewDecodeWidth;
  final width = views.first.physicalSize.width.round();
  if (width <= 0) return previewDecodeWidth;
  return width > previewDecodeWidth ? previewDecodeWidth : width;
}

Widget previewForImage({Uint8List? bytes, String? path}) {
  final decodeWidth = previewDecodeWidthForScreen();
  if (bytes != null) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: Layout.mediaPreviewMaxHeight),
      child: Image.memory(bytes, fit: BoxFit.contain, cacheWidth: decodeWidth),
    );
  }
  if (path != null) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: Layout.mediaPreviewMaxHeight),
      child: Image.file(
        File(path),
        fit: BoxFit.contain,
        // صورة ١٠٨ ميجابكسل بتتفك كاملة = ~٤٠٠ ميجا ذاكرة، والتطبيق بيقع
        // قبل ما المستخدم يشوف المعاينة. المعاينة مش بتتعرض أعرض من
        // الشاشة، فالفك بمقاس الشاشة بيدّي نفس الشكل بجزء صغير من الذاكرة.
        cacheWidth: decodeWidth,
        errorBuilder: (_, __, ___) =>
            const _PreviewFallback(icon: Icons.image_outlined),
      ),
    );
  }
  return const _PreviewFallback(icon: Icons.image_outlined);
}

/// معاينة الفيديو قبل الإرسال: أول فريم حقيقي لو اتوفر.
///
/// الفريم بييجي من `VideoService.thumbnailFor` على الموبايل ومن
/// `probeVideoBytes` على الويب. قبل كده كانت معاينة الفيديو أيقونة فيلم
/// رمادية على مربع فاضي مهما كان الفيديو واضح، والمستخدم ما كانش شايف
/// اللي بيبعته. لو الفريم مش متاح (ملف مش مقروء) بنرجع للأيقونة.
Widget previewForVideo({Uint8List? bytes}) {
  if (bytes == null || bytes.isEmpty) return previewFallback(isVideo: true);
  return ConstrainedBox(
    constraints: const BoxConstraints(maxHeight: Layout.mediaPreviewMaxHeight),
    child: Image.memory(
      bytes,
      fit: BoxFit.contain,
      // نفس سقف معاينة الصور: فريم ١٠٨٠p مش محتاج يتفك بأكتر من الشاشة.
      cacheWidth: previewDecodeWidthForScreen(),
      errorBuilder: (_, __, ___) => previewFallback(isVideo: true),
    ),
  );
}

/// معاينة فيديو بتحمّل أول فريم بنفسها.
///
/// الشاشة بتفتح فورًا بالأيقونة، والفريم بيحلّ محلها أول ما يجهز: استخراج
/// الفريم async (بلجن على الموبايل، عنصر <video> على الويب) وممكن يتأخر
/// أو يفشل، فما ينفعش يوقف فتح المعاينة. قبل كده معاينة الفيديو كانت
/// أيقونة فيلم رمادية على مربع فاضي مهما كان الفيديو واضح.
class VideoPreviewFrame extends StatefulWidget {
  const VideoPreviewFrame({
    super.key,
    this.path,
    this.bytes,
    this.mime = 'video/mp4',
    this.loader,
  });

  /// الموبايل: مسار الملف المختار.
  final String? path;

  /// الويب: بايتات الملف.
  final Uint8List? bytes;

  final String mime;

  /// خطّاف للاختبارات: بيرجّع الفريم بدل البلجن/المتصفح.
  final Future<Uint8List?> Function()? loader;

  @override
  State<VideoPreviewFrame> createState() => _VideoPreviewFrameState();
}

class _VideoPreviewFrameState extends State<VideoPreviewFrame> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final Uint8List? bytes =
          await (widget.loader != null ? widget.loader!() : _extract());
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) return;
      setState(() => _bytes = bytes);
    } catch (_) {
      // فشل الاستخراج: الأيقونة بتفضل زي ما هي.
    }
  }

  Future<Uint8List?> _extract() async {
    final String? path = widget.path;
    if (path != null) {
      final File? thumb = await VideoService.instance.thumbnailFor(File(path));
      if (thumb != null && await thumb.exists()) return thumb.readAsBytes();
      return null;
    }
    final Uint8List? bytes = widget.bytes;
    if (kIsWeb && bytes != null) {
      final probe = await probeVideoBytes(bytes, mime: widget.mime);
      return probe?.thumbnail;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => previewForVideo(bytes: _bytes);
}

/// بديل هادي لما المصغرة مش متاحة (فيديو لسه بيتقرأ، ملف غريب).
Widget previewFallback({bool isVideo = false}) => _PreviewFallback(
  icon: isVideo ? Icons.movie_outlined : Icons.insert_drive_file_outlined,
);

class _PreviewFallback extends StatelessWidget {
  const _PreviewFallback({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    // الارتفاع المثبت بيتقص على مساحة الأب (Flexible فوقه)، والأيقونة
    // بتصغر معاه بدل ما تطفح لو المساحة أقل من مقاسها.
    return Container(
      height: 220,
      width: 220,
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(context.radii.lg),
      ),
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Icon(icon, size: 64, color: c.textSecondary),
        ),
      ),
    );
  }
}
