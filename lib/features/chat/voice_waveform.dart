import 'dart:async';

import 'package:audio_waveforms/audio_waveforms.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../core/design_tokens/voice_tokens.dart';
import '../../theme/app_theme.dart';


/// موجة صوتية حقيقية لرسالة صوتية.
///
/// البيانات بتتستخرج من الملف نفسه مرة واحدة (مش رسمة تزيين)، وبتتخزن
/// في الذاكرة للمحادثة، والتقدم بيتحسب من موضع التشغيل الفعلي.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.path,
    required this.position,
    required this.total,
    required this.onSeek,
    this.stored,
    this.width = 120,
    this.height = 26,
    this.scrubbable = false,
    this.playedColor,
    this.pendingColor,
  });

  /// ألوان الموجة: المتلوّن (اللي اتسمع) والباهت. null = ألوان الثيم.
  final Color? playedColor;
  final Color? pendingColor;

  /// السحب على الموجة للتنقل جوه الرسالة.
  ///
  /// بيتفعّل وقت التشغيل بس: وقت السكون السحب الأفقي على الفقاعة معناه
  /// «رد على الرسالة» (SwipeToReply)، ومش صح نسحبه منه. أثناء التشغيل
  /// واتساب بتخلي السحب على الموجة تنقّل — وده اللي بيتعمل هنا.
  final bool scrubbable;

  /// مسار الملف المحلي (من الكاش).
  final String path;

  /// الموجة المحفوظة مع الرسالة نفسها (٤٨ قيمة ٠..١٠٠).
  ///
  /// بترسم **قبل** ما الملف ينزل: كانت الفقاعة بتفضل شريط فاضي لحد ما
  /// الصوت يتحمّل، وده اللي المستخدم شافه كرسالة صوتية فاضية. لو موجودة
  /// مش بنستخرج حاجة من الملف أصلاً.
  final List<int>? stored;
  final Duration position;
  final Duration total;
  final ValueChanged<Duration> onSeek;
  final double width;
  final double height;

  /// ذاكرة صغيرة للموجات: نفس الملف ما يتستخرجش كل مرة.
  ///
  /// محدودة بـ[_cacheLimit] عشان ما تكبرش طول عمر الجلسة: كل محادثة بتفتح
  /// ملفات صوت جديدة، ومن غير حد أقصى الماب بيفضل شايل كل حاجة اتشغلت.
  static final Map<String, List<double>> _cache = <String, List<double>>{};
  static const int _cacheLimit = 150;

  /// عرض العمود + الفراغ اللي جنبه: منه بنحسب كام عمود يدخل في عرض الفقاعة
  /// الفعلي بدل ما نرسم ٤٨ عمود ثابت مهما كان العرض.
  static const double _barStride =
      Sizes.waveformBarWidth + Sizes.waveformBarGap;

  /// أقل وأكتر عدد أعمدة: تحت الأدنى الموجة بتبقى خطوط قليلة، وفوق
  /// الأقصى بتتلزق في عرض ضيق.
  static const int _minBars = 8;
  static const int _maxBars = 48;

  /// Neutral placeholder bars when extraction is unavailable. These are not
  /// audio-derived samples, but playback progress still moves across them.
  static const List<double> _fallbackSamples = <double>[
    0.28, 0.52, 0.34, 0.72, 0.44, 0.86, 0.38, 0.61,
  ];

  /// عدد الأعمدة اللي بياخدها عرض معيّن.
  static int barsForWidth(double width) =>
      (width / _barStride).floor().clamp(_minBars, _maxBars);

  /// إعادة عيّنة: بنقسّم الـ٤٨ عيّنة الأصلية على عدد الأعمدة المطلوب
  /// وناخد متوسط كل جزء — فالموجة بتفضل بنفس الشكل وبتتقاس على العرض.
  /// عدد مرات الحساب الفعلي (مش كل نداء): التست بيقيس إن `build` مابيعيدهوش.
  @visibleForTesting
  static int debugResamples = 0;

  static List<double> resample(List<double> source, int count) {
    if (source.isEmpty || count <= 0 || source.length == count) return source;
    debugResamples++;
    final out = <double>[];
    for (var i = 0; i < count; i++) {
      final start = (i * source.length / count).floor();
      final end =
          (((i + 1) * source.length) / count).ceil().clamp(start + 1, source.length);
      var sum = 0.0;
      for (var j = start; j < end; j++) {
        sum += source[j];
      }
      out.add(sum / (end - start));
    }
    return out;
  }

  static bool _clearRegistered = false;

  /// الموجات ملك الحساب: بتتمسح مع كاش الميديا ومع الخروج.
  static int _epoch = 0;

  static void _registerClearOnce() {
    if (_clearRegistered) return;
    _clearRegistered = true;
    MediaCache.registerMemoryCache(_clearAll);
  }

  /// مسح الكاش مع تسجيل الخروج/مسح الميديا: العصر بيتزوّد عشان أي قراءة
  /// شغالة ما تعيد تلويث الخريطة ببيانات الحساب القديم.
  static void _clearAll() {
    _epoch++;
    _cache.clear();
  }

  static void _remember(String path, List<double> samples) {
    if (_cache.length >= _cacheLimit && !_cache.containsKey(path)) {
      _cache.remove(_cache.keys.first); // الأقدم
    }
    _cache[path] = samples;
  }

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform> {
  List<double>? _samples;

  /// نتيجة إعادة العيّنة محفوظة: `build` بيشتغل مع كل تحديث موضع (٤–٥
  /// مرات في الثانية أثناء التشغيل)، و`resample` كانت بتلف على ٤٨ عيّنة
  /// وتعمل ليستة جديدة كل مرة — نفس المدخل ونفس العرض، نفس النتيجة.
  List<double>? _resampled;
  List<double>? _resampledFrom;
  int? _resampledFor;

  List<double> _samplesFor(List<double> raw, int count) {
    if (identical(_resampledFrom, raw) && _resampledFor == count) {
      return _resampled!;
    }
    final List<double> out = VoiceWaveform.resample(raw, count);
    _resampledFrom = raw;
    _resampledFor = count;
    _resampled = out;
    return out;
  }

  /// آخر موضع طلبناه بالسحب: بنمنع نداء seek لكل بكسل (بيكسّر الصوت).
  Duration? _lastSeek;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(VoiceWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path ||
        oldWidget.stored != widget.stored) {
      _load();
    }
  }

  Future<void> _load() async {
    final stored = widget.stored;
    if (stored != null && stored.length >= VoiceWaveform._minBars) {
      setState(() {
        _samples = <double>[
          for (final int v in stored) (v.clamp(0, 100)) / 100.0,
        ];
      });
      return;
    }
    VoiceWaveform._registerClearOnce();
    // المسار وقت البدء: لو الودجت اتغيّر وهو بينتظر، البيانات دي بتاعة
    // المسار القديم ومش لازم تتحفظ باسم الجديد.
    final path = widget.path;
    final int epoch = VoiceWaveform._epoch;
    final cached = VoiceWaveform._cache[path];
    if (cached != null) {
      setState(() => _samples = cached);
      return;
    }
    try {
      final controller = WaveformExtractionController();
      final data = await controller.extractWaveformData(
        path: path,
        noOfSamples: 48,
      );
      final List<double> samples = data.isEmpty ? VoiceWaveform._fallbackSamples : data;
      if (epoch == VoiceWaveform._epoch && data.isNotEmpty) {
        VoiceWaveform._remember(path, samples);
      }
      if (mounted && path == widget.path) setState(() => _samples = samples);
    } catch (_) {
      // Web/unsupported decoders may fail even when playback works.
      if (mounted && path == widget.path) {
        setState(() => _samples = VoiceWaveform._fallbackSamples);
      }
    }
  }

  /// التنقل لموضع نسبي من عرض الموجة.
  ///
  /// [localPosition] بالنسبة للودجت نفسه، فالنسبة دي هي نفسها اللي
  /// الرسّام بيستخدمها للتقدم — يعني اللي بتشوفه تحت صباعك هو اللي
  /// بيتشغّل.
  void _seekTo(Offset localPosition) {
    if (widget.total.inMilliseconds <= 0) return;
    final double ratio = (localPosition.dx / widget.width).clamp(0.0, 1.0);
    final Duration target = widget.total * ratio;
    final Duration? last = _lastSeek;
    if (last != null &&
        (target - last).inMilliseconds.abs() <
            VoiceTokens.seekThrottleMs) {
      return;
    }
    _lastSeek = target;
    widget.onSeek(target);
  }

  @override
  Widget build(BuildContext context) {
    final raw = _samples;
    final samples = raw == null
        ? null
        : _samplesFor(raw, VoiceWaveform.barsForWidth(widget.width));
    final progress = widget.total.inMilliseconds <= 0
        ? 0.0
        : (widget.position.inMilliseconds / widget.total.inMilliseconds)
            .clamp(0.0, 1.0);
    return GestureDetector(
      onTapDown: (details) => _seekTo(details.localPosition),
      onHorizontalDragStart:
          widget.scrubbable ? (d) => _seekTo(d.localPosition) : null,
      onHorizontalDragUpdate:
          widget.scrubbable ? (d) => _seekTo(d.localPosition) : null,
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: samples == null
            ? const Center(
                child: SizedBox(
                  height: 12,
                  width: 12,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            : samples.isEmpty
                ? Container(
                    height: 2,
                    color: context.colors.border,
                    margin: EdgeInsets.symmetric(vertical: (widget.height - 2) / 2),
                  )
                : CustomPaint(
                    painter: _WavePainter(
                      samples: samples,
                      progress: progress,
                      played: widget.playedColor ?? context.colors.primary,
                      pending:
                          widget.pendingColor ?? context.colors.textDisabled,
                    ),
                  ),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  _WavePainter({
    required this.samples,
    required this.progress,
    required this.played,
    required this.pending,
  });

  final List<double> samples;
  final double progress;
  final Color played;
  final Color pending;

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.isEmpty) return;
    const barWidth = Sizes.waveformBarWidth;
    // الـpitch ثابت (عمود + فراغ)، مش موزّع بالتساوي على العرض: التوزيع
    // كان بيباعد الأعمدة لما عددها يقل، فالموجة تبان متقطّعة بخانات فاضية.
    const pitch = barWidth + Sizes.waveformBarGap;
    final paint = Paint()..strokeCap = StrokeCap.round;
    final cutoff = progress * samples.length;
    for (var i = 0; i < samples.length; i++) {
      final normalized = samples[i].clamp(0.0, 1.0);
      final barHeight =
          (normalized * size.height).clamp(Sizes.waveformMinBarHeight, size.height);
      final x = i * pitch + barWidth / 2;
      paint.color = i < cutoff ? played : pending;
      canvas.drawLine(
        Offset(x, (size.height - barHeight) / 2),
        Offset(x, (size.height + barHeight) / 2),
        paint..strokeWidth = barWidth,
      );
    }
    // نقطة التقدم: دايرة صغيرة على أول الموجة اللي لسه ما اتسمعتش —
    // واتساب بيرسمها عشان تعرف مكانك من نظرة.
    if (progress < 1) {
      final double x = (progress * size.width).clamp(0.0, size.width);
      canvas.drawCircle(
        Offset(x, size.height / 2),
        Sizes.waveformDotRadius,
        Paint()
          ..color = played
          ..isAntiAlias = true,
      );
    }
  }

  @override
  bool shouldRepaint(_WavePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.samples != samples ||
      oldDelegate.played != played ||
      oldDelegate.pending != pending;
}
