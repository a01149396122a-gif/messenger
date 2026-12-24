import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../data/media_cache.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import 'voice_waveform.dart';

/// فقاعة الرسالة الصوتية.
///
/// ودجت عرض بس: كل اللي محتاجاه من الشات بيوصل كمعاملات — وقت الرسالة
/// والتكات جايين كـ[meta] جاهز، والمدة من [seconds]، وستايل النص من
/// [style]. عشان كده إعادة بناء الشات مش شرط لإعادة رسم الفقاعة.
///
/// موضع التشغيل بيوصل كـ[ValueListenable]: النبضة الواحدة بتعيد بناء
/// الفقاعة الشغالة بس (جوه [RepaintBoundary])، مش الشات كله.
///
/// العرض من مدة التسجيل: القصيرة أضيق والطويلة بتوصل للسقف (زي واتساب)،
/// والارتفاع مجموع الموجة وصف الميتا فمابيتغيّرش مع المدة.
class ChatVoiceBubble extends StatelessWidget {
  const ChatVoiceBubble({
    super.key,
    required this.path,
    required this.playing,
    required this.playingPath,
    required this.position,
    required this.seconds,
    required this.total,
    required this.meta,
    required this.style,
    required this.speed,
    this.waveform,
    required this.onToggle,
    required this.onSeek,
    required this.onCycleSpeed,
    this.loading = false,
  });

  /// مسار المرفق في التخزين — منه بنجيب الملف المحلي اللي بيترسم منه الموجة.
  final String path;

  /// الموجة المحفوظة مع الرسالة (٤٨ قيمة ٠..١٠٠).
  ///
  /// من غيرها الفقاعة كانت بتفضل شريط فاضي لحد ما الملف ينزل — وده اللي
  /// المستخدم شافه كرسالة صوتية فاضية. دلوقتي بترسم من الأرقام على طول.
  final List<int>? waveform;

  /// الرسالة دي هي اللي بتتشغّل دلوقتي؟
  final bool playing;

  /// الملف اللي بيتشغّل فعلًا (ملف على الجهاز، أو لينك موقّع على الويب).
  final String? playingPath;

  /// موضع التشغيل الحالي.
  final ValueListenable<Duration> position;

  /// مدة التسجيل بالثواني (اللي بتتعرض والرسالة واقفة).
  final int seconds;

  /// المدة الكاملة اللي بيتحسب عليها موضع الموجة.
  final Duration total;

  /// وقت الرسالة وعلامة القراءة، جاهزين من الشات (نفس ميتا فقاعات النص).
  final Widget meta;

  /// ستايل نص المدة — نفس ستايل وقت الرسالة اللي جنبه.
  final TextStyle style;

  /// سرعة التشغيل الحالية (1x / 1.5x / 2x).
  final double speed;

  /// تشغيل/إيقاف.
  final VoidCallback onToggle;

  /// نقل موضع التشغيل من الموجة.
  final ValueChanged<Duration> onSeek;

  /// الزرار الصغير اللي بيقلب السرعة وقت التشغيل.
  final VoidCallback onCycleSpeed;

  /// الملف بيتنزّل دلوقتي: مؤشر صغير مكان أيقونة التشغيل.
  final bool loading;

  /// ذاكرة صغيرة للموجات: نفس الملف ما يتستخرجش كل مرة.
  static final Map<String, Future<File?>> _files = <String, Future<File?>>{};

  /// آخر مرة فشل فيها تنزيل مسار، عشان ما نعيدش المحاولة مع كل إعادة بناء.
  static final Map<String, DateTime> _failedAt = <String, DateTime>{};

  /// سقف الخريطتين: من غير سقف بيكبروا مع كل مسار اتفتح في الجلسة.
  static const int maxCachedFiles = 64;

  static bool _clearRegistered = false;

  static void _registerClearOnce() {
    if (_clearRegistered) return;
    _clearRegistered = true;
    MediaCache.registerMemoryCache(clearMemory);
  }

  /// بيتنادى مع مسح الكاش ومع تسجيل الخروج.
  ///
  /// من غير الربط ده، [_files] بيفضل شايل `Future<File>` لملف الكاش اللي
  /// اتمسح، فالفقاعة تعرض موجة لملف مش موجود.
  @visibleForTesting
  static void clearMemory() {
    _files.clear();
    _failedAt.clear();
  }

  /// مهلة إعادة المحاولة بعد فشل التنزيل.
  @visibleForTesting
  static Duration retryAfter = const Duration(seconds: 20); // design-lint: ok (مهلة، مش حركة)

  /// الملف المحلي للفقاعة، مع تنزيل أول مرة.
  ///
  /// [MediaCache.get] بتنزّل، و`lookup` كانت بتقرا الكاش بس — فالصوت ما
  /// كانش بيتحمّل أبدًا. والأهم: الـ`Future` اللي نتيجته `null` كان بيتحبس
  /// في [_files] لطول عمر التطبيق، فأي محاولة بعد كده كانت بتشوف نفس
  /// الـ`null` للأبد. دلوقتي المفتاح بيتشال لما النتيجة تفشل، والفشل نفسه
  /// بيتسجّل بمهلة صغيرة عشان ما نضربش الشبكة مع كل إعادة بناء.
  /// نفس [_fileFor] بس الميمو **متزامن**.
  ///
  /// [_fileFor] دالة `async`، فكل نداء بيرجّع كائن `Future` جديد حتى لو
  /// الشغل نفسه متخزّن في `_files`. [FutureBuilder] بيقارن الـfuture باللي
  /// قبله، فكان بيشوفه اتغيّر في كل إعادة بناء ويرجّع الموجة لحالة
  /// الانتظار. الدالة دي بترجّع نفس الكائن للنداءات المتكررة.
  static Future<File?> _fileForCached(String path) =>
      _files[path] ??= _fileFor(path);

  static Future<File?> _fileFor(String path) async {
    _registerClearOnce();
    final DateTime? failed = _failedAt[path];
    if (failed != null && DateTime.now().difference(failed) < retryAfter) {
      return Future<File?>.value();
    }
    final Future<File?>? cached = _files[path];
    if (cached != null) {
      // الملف ممكن يكون اتمسح من الكاش (تنظيف الحجم) وهو لسه ضمن آخر ٦٤
      // مسار — بنتحقق قبل ما نسلم Future بيشاور على ملف مش موجود.
      final file = await cached;
      if (file == null) return cached;
      if (await file.exists()) {
        // آخر استخدام: بننقله لآخر الخريطة عشان الإخلاء يبقى LRU مش FIFO.
        // identical: نداءين على نفس المسار ممكن يصحوا من await الـexists
        // في نفس اللحظة، وواحد منهم ممكن يكون حطّ Future جديد.
        if (identical(_files[path], cached)) {
          _files
            ..remove(path)
            ..[path] = cached;
        }
        return cached;
      }
      // الملف راح من الكاش: بنشيل المدخل بس لو لسه هو نفسه.
      if (identical(_files[path], cached)) _files.remove(path);
    }
    final Future<File?> future = MediaCache.instance.get(path);
    if (!_files.containsKey(path)) {
      if (_files.length >= maxCachedFiles) _files.remove(_files.keys.first);
      if (_failedAt.length >= maxCachedFiles) {
        _failedAt.remove(_failedAt.keys.first);
      }
    }
    _files[path] = future;
    future.then<void>((File? file) {
      if (file == null) {
        if (identical(_files[path], future)) _files.remove(path);
        _failedAt[path] = DateTime.now();
      } else {
        _failedAt.remove(path);
      }
    }, onError: (Object _) {
      if (identical(_files[path], future)) _files.remove(path);
      _failedAt[path] = DateTime.now();
    });
    return future;
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: InkWell(
        // وقت التحميل مفيش دوس: كان كل دوسة بتكرر onToggle وتبدأ محاولة
        // تنزيل/تشغيل جديدة فوق اللي شغالة.
        onTap: loading ? null : onToggle,
        borderRadius: BorderRadius.circular(context.radii.pill),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // على شاشة أضيق من العرض الثابت بناخد المتاح بدل ما نفيض بره
            // الفقاعة؛ العرض بيفضل ثابت على نفس الشاشة.
            final double wanted = widthForSeconds(seconds);
            final double width = constraints.maxWidth.isFinite &&
                    constraints.maxWidth < wanted
                ? constraints.maxWidth
                : wanted;
            // الموجة بتاخد اللي فاضل بعد زرار التشغيل والفراغ اللي جنبه.
            // clamp: على شاشة ضيقة أو سبليت العرض المتبقي ممكن يبقى سالب،
            // وSizedBox بعرض سالب بيرمي في الـlayout.
            final double waveWidth =
                (width - Sizes.voicePlayButton - Space.u10)
                    .clamp(0.0, double.infinity);

            Widget content(Duration at) {
              return Row(
                children: <Widget>[
                  _VoicePlayButton(
                    path: path,
                    playing: playing,
                    loading: loading,
                    onToggle: onToggle,
                  ),
                  const SizedBox(width: Space.u10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          height: Sizes.voiceWaveHeight,
                          child: _wave(context, waveWidth, at),
                        ),
                        const SizedBox(height: Space.u2),
                        // الصف الرفيع: المدة، وقت الرسالة، وعلامة القراءة —
                        // على طرف الفقاعة زي واتساب. الارتفاع ثابت عشان
                        // الفقاعة ما تتغيّرش لما زرار السرعة يظهر.
                        SizedBox(
                          height: Sizes.voiceMetaRowHeight,
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Directionality(
                              textDirection: TextDirection.rtl,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    formatVoiceDuration(
                                      playing ? at.inSeconds : seconds,
                                    ),
                                    // المدة بتتحرك كل ثانية أثناء التشغيل:
                                    // أرقام بعرض ثابت عشان العرض ما يهزش.
                                    style: style.copyWith(
                                      fontFeatures: const <FontFeature>[
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: Space.u6),
                                  meta,
                                  if (playing) ...<Widget>[
                                    const SizedBox(width: Space.u6),
                                    GestureDetector(
                                      onTap: onCycleSpeed,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: Space.u6,
                                          vertical: Space.u1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: context.colors.card,
                                          borderRadius: BorderRadius.circular(
                                            context.radii.pill,
                                          ),
                                        ),
                                        child: Text(
                                          formatVoiceSpeed(speed),
                                          style: context.typography.meta
                                              .copyWith(
                                            color: context.colors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }

            if (!playing) {
              return SizedBox(width: width, child: content(Duration.zero));
            }
            return SizedBox(
              width: width,
              child: ValueListenableBuilder<Duration>(
                valueListenable: position,
                builder: (BuildContext context, Duration at, Widget? _) =>
                    content(at),
              ),
            );
          },
        ),
      ),
    );
  }

  /// موجات باهتة مكان الموجة الحقيقية لحد ما الملف يوصل.
  ///
  /// أيقونة واحدة كانت بتبان كأنها زرار أو رسالة خطأ؛ الأعمدة دي بتقول
  /// «صوت» من غير ما تدّعي إنها موجة مقاسة.
  Widget _placeholderWave(BuildContext context, double waveWidth) {
    const List<double> heights = <double>[
      Space.u6,
      Space.u12,
      Space.u20,
      Space.u8,
      Space.u16,
      Space.u24,
      Space.u10,
      Space.u4,
    ];
    final Color color = context.colors.textSecondary;
    // عدد الأعمدة على قد المساحة: ٨ أعمدة = ٥٦px ثابتة، وكانت بتفيض
    // (شريط أصفر) على فقاعة أضيق من كده.
    final double barStride = Space.u3 + Space.u4;
    final int count = (waveWidth / barStride).floor().clamp(1, heights.length);
    return Row(
      children: <Widget>[
        for (final double h in heights.take(count))
          Container(
            width: Space.u3,
            height: h,
            margin: const EdgeInsetsDirectional.only(end: Space.u4),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(Radii.r2),
            ),
          ),
      ],
    );
  }

  /// الموجة: الحقيقية وقت التشغيل، والملف المحلي وقت السكون، وأعمدة باهتة
  /// لو الملف لسه ما اتنزّلش (مفيش موجة مزيفة).
  Widget _wave(BuildContext context, double waveWidth, Duration at) {
    if (playing && playingPath != null) {
      return VoiceWaveform(
        path: playingPath!,
        stored: waveform,
        position: at,
        total: total,
        onSeek: onSeek,
        width: waveWidth,
        height: Sizes.voiceWaveHeight,
      );
    }
    return FutureBuilder<File?>(
      // الـfuture محفوظ لكل مسار: بناء واحد جديد مع كل إعادة رسم كان
      // بيرجّع الموجة لأيقونة وتاني، نفس علة الرفّة.
      future: _fileForCached(path),
      builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
        final file = snapshot.data;
        if (file == null) {
          // الملف لسه ما نزلش: الموجة المحفوظة بتغطي المكان بدل شريط فاضي.
          if (waveform != null && waveform!.isNotEmpty) {
            return VoiceWaveform(
              path: '',
              stored: waveform,
              position: Duration.zero,
              total: total,
              onSeek: (Duration target) => onToggle(),
              width: waveWidth,
              height: Sizes.voiceWaveHeight,
            );
          }
          return SizedBox(
            width: waveWidth,
            height: Sizes.voiceWaveHeight,
            child: _placeholderWave(context, waveWidth),
          );
        }
        return VoiceWaveform(
          path: file.path,
          stored: waveform,
          position: Duration.zero,
          total: total,
          // الدوس على الموجة والرسالة واقفة بيشغّلها (زي زرار التشغيل).
          onSeek: (Duration target) => onToggle(),
          width: waveWidth,
          height: Sizes.voiceWaveHeight,
        );
      },
    );
  }
}

/// عرض فقاعة الصوت من المدة: القصيرة أضيق، والطويلة بتقف عند السقف.
///
/// قبل كده كان العرض ثابت لكل الرسايل، فثانية واحدة و١٠٠ ثانية ليهم نفس
/// الحجم — ومش ممكن تعرف مدة الرسالة من شكلها.
double widthForSeconds(int seconds) {
  const int minAt = Sizes.voiceBubbleMinAtSeconds;
  const int fullAt = Sizes.voiceBubbleFullAtSeconds;
  final int clamped = seconds.clamp(minAt, fullAt);
  final double t = (clamped - minAt) / (fullAt - minAt);
  return Sizes.voiceBubbleMinWidth +
      (Sizes.voiceBubbleWidth - Sizes.voiceBubbleMinWidth) * t;
}

/// مدة الرسالة الصوتية بصيغة m:ss بأرقام عربية-هندية.
String formatVoiceDuration(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return Ar.digits('$minutes:${rest.toString().padLeft(2, '0')}');
}

/// «1x» و«1.5x» و«2x» — زي واتساب، من غير «2.0x».
String formatVoiceSpeed(double speed) {
  if (speed == speed.roundToDouble()) return '${Ar.number(speed.round())}x';
  return '${Ar.digits(speed.toStringAsFixed(1))}x';
}

/// زر التشغيل بأربع حالات: تحميل / تشغيل / إيقاف / إعادة محاولة.
///
/// الفشل معروف من نفس مسار الفقاعة ([ChatVoiceBubble._fileFor]): لما
/// التنزيل يفشل الزر بيعرض سهم إعادة محاولة بدل مثلث التشغيل، والضغط
/// بيمسح علامة الفشل ويعيد التنزيل فورًا بدل ما يستنى مهلة retryAfter.
class _VoicePlayButton extends StatefulWidget {
  const _VoicePlayButton({
    required this.path,
    required this.playing,
    required this.loading,
    required this.onToggle,
  });

  final String path;
  final bool playing;
  final bool loading;
  final VoidCallback onToggle;

  @override
  State<_VoicePlayButton> createState() => _VoicePlayButtonState();
}

class _VoicePlayButtonState extends State<_VoicePlayButton> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_watch());
  }

  @override
  void didUpdateWidget(_VoicePlayButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) unawaited(_watch());
  }

  /// متابعة نتيجة تنزيل الملف: الفشل بيحوّل الزر لحالة إعادة المحاولة.
  Future<void> _watch() async {
    final String path = widget.path;
    bool failed;
    try {
      final File? file = await ChatVoiceBubble._fileFor(path);
      failed = file == null;
    } catch (_) {
      // نفس معنى null: الملف مش موجود دلوقتي، والزر يبقى إعادة محاولة.
      failed = true;
    }
    if (!mounted || path != widget.path) return;
    if (failed != _failed) setState(() => _failed = failed);
  }

  /// إعادة المحاولة اليدوية: بنمسح علامة الفشل والمهلة، والضغط بيعيد
  /// التنزيل فورًا بدل ما يستنى مهلة retryAfter.
  void _retry() {
    ChatVoiceBubble._failedAt.remove(widget.path);
    ChatVoiceBubble._files.remove(widget.path);
    setState(() => _failed = false);
    unawaited(_watch());
    widget.onToggle();
  }

  @override
  Widget build(BuildContext context) {
    final Color foreground = context.colors.onAccentGold;
    final Widget child;
    if (widget.loading) {
      child = Padding(
        padding: const EdgeInsets.all(Space.u10),
        child: CircularProgressIndicator(
          strokeWidth: Sizes.borderWidth,
          color: foreground,
        ),
      );
    } else if (_failed) {
      // فشل التحميل: بنعرض زرار التشغيل زي واتساب (مش أيقونة إعادة تحميل)
      // والدوس بيعيد المحاولة وينزّل ويشغّل. المستخدم شاف السهم الدائري
      // فافتكره زرار تشغيل معطوب، والزرار اللي بيوعد بالتشغيل هو الصح.
      child = Icon(
        Icons.play_arrow_rounded,
        size: 22, // design-lint: ok (نقل حرفي لمقاس 22 من الشات، مفيش توكن ليه)
        color: foreground,
      );
    } else {
      child = Icon(
        widget.playing ? Icons.stop_rounded : Icons.play_arrow_rounded,
        size: 22, // design-lint: ok (نقل حرفي لمقاس 22 من الشات، مفيش توكن ليه)
        color: foreground,
      );
    }
    // الاسم بيتغيّر مع الحالة: «تشغيل» / «إيقاف» / «إعادة محاولة» /
    // «بيحمّل». قبل كده الزر كان أيقونة عريانة من غير أي Semantics، فقارئ
    // الشاشة كان بيقول «زرار» وخلاص.
    final String label = widget.loading
        ? 'بيحمّل الرسالة الصوتية'
        : _failed
            ? 'إعادة محاولة تشغيل الرسالة الصوتية'
            : widget.playing
                ? 'إيقاف الرسالة الصوتية'
                : 'تشغيل الرسالة الصوتية';
    return Semantics(
      button: true,
      enabled: !widget.loading,
      label: label,
      child: GestureDetector(
        onTap: widget.loading ? null : (_failed ? _retry : widget.onToggle),
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: Sizes.voicePlayButton,
          width: Sizes.voicePlayButton,
          decoration: BoxDecoration(
            color: context.p.accent,
            shape: BoxShape.circle,
          ),
          child: child,
        ),
      ),
    );
  }
}
