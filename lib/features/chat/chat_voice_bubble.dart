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
/// المقاس ثابت زي واتساب: العرض من [Sizes.voiceBubbleWidth] والارتفاع مجموع
/// الموجة وصف الميتا، فكل الرسايل الصوتية بنفس الشكل مهما كان طول التسجيل أو
/// شكل الموجة.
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
    this.playColor,
    this.avatar,
    this.wavePlayed,
    this.wavePending,
  });

  /// ألوان الموجة المقيسة من واتساب (المتلوّن والباهت).
  final Color? wavePlayed;
  final Color? wavePending;

  /// صورة المرسل جوه الفقاعة (الواردة بس، زي واتساب).
  final Widget? avatar;

  /// لون مثلث التشغيل: لون نص الفقاعة. مفيش دايرة وراه، فأي لون
  /// تعبئة هيكون مش مقروء على الفقاعة.
  final Color? playColor;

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
  static Future<File?> _fileForCached(String path) {
    final Future<File?>? existing = _files[path];
    if (existing != null) {
      // آخر استخدام: بننقله لآخر الخريطة عشان الإخلاء يبقى LRU مش FIFO.
      _files
        ..remove(path)
        ..[path] = existing;
      return existing;
    }
    // الميمو بيتحط هنا، مش جوه [_fileFor]: [_fileFor] دالة `async` فبترجّع
    // Future ملفوف حوالين الشغل الحقيقي. لما كانت هي اللي بتحط
    // `_files[path] = future`، الخريطة كانت بتشيل الـFuture الملفوف وشرط
    // `identical` في التنضيف كان بيقارن بحاجة تانية — فالمدخل ما كانش
    // بيتشال أبدًا، والرسالة اللي فشل تنزيلها أول مرة تفضل من غير موجة
    // ومن غير تشغيل لطول الجلسة.
    // `lookup` مش `_fileFor`: فحص الكاش من غير تنزيل. قبل كده بناء الفقاعة
    // نفسه (FutureBuilder) كان بينزّل ملف الصوت لمجرد إنها ظهرت على الشاشة.
    // التنزيل بقى عند أول تشغيل بس (`_toggleVoice`).
    final Future<File?> future = MediaCache.instance.lookup(path);
    _files[path] = future;
    if (_files.length > maxCachedFiles) _files.remove(_files.keys.first);
    future.then<void>((File? file) {
      if (file == null) {
        // مش في الكاش = لسه ما اتنزّلش، مش فشل: من غير `_failedAt` عشان
        // ما نمنعش المحاولة الأولى لما المستخدم يدوس.
        if (identical(_files[path], future)) _files.remove(path);
      } else {
        _failedAt.remove(path);
      }
    }, onError: (Object _) {
      if (identical(_files[path], future)) _files.remove(path);
      _failedAt[path] = DateTime.now();
    });
    return future;
  }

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
    // التنزيل نفسه. تسجيل النتيجة في [_files] و[_failedAt] مسؤولية
    // [_fileForCached] (شوف التعليق هناك) — هنا بنرجّع الشغل بس.
    return MediaCache.instance.get(path);
  }

  @override
  Widget build(BuildContext context) {
    // الترتيب حرفي زي واتساب (قرار المستخدم): الصورة على الشمال، الموجة،
    // والزرار على اليمين — والوقت شمال والمدة يمين. واتساب ما بيعكسش
    // عناصر فقاعة الصوت في الواجهة العربية، فبنثبّت اتجاه الفقاعة نفسها
    // LTR والوقت جوّاه معزول باتجاهه.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        child: InkWell(
        // وقت التحميل مفيش دوس: كان كل دوسة بتكرر onToggle وتبدأ محاولة
        // تنزيل/تشغيل جديدة فوق اللي شغالة.
        onTap: loading ? null : onToggle,
        // كبسولة: زرار تشغيل أيقوني جوه حبّة الصوت، مش زرار نص (قاعدة الاستدارة).
        borderRadius: BorderRadius.circular(context.radii.pill),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            // على شاشة أضيق من العرض الثابت بناخد المتاح بدل ما نفيض بره
            // الفقاعة؛ العرض بيفضل ثابت على نفس الشاشة.
            final double width = constraints.maxWidth.isFinite &&
                    constraints.maxWidth < Sizes.voiceBubbleWidth
                ? constraints.maxWidth
                : Sizes.voiceBubbleWidth;
            // الموجة بتاخد اللي فاضل بعد الصورة وزرار التشغيل والفراغات
            // اللي بينهم. العرض بيتحسب قبل البناء (مش جوه LayoutBuilder):
            // الـFutureBuilder بيعمل Future جديد لكل بناء، فلو اتحسب في
            // الـlayout كان كل pass بيسأل التنزيل من جديد وما بيستقرش.
            final double leading =
                avatar != null ? Sizes.voiceAvatarSize + Space.u8 : 0;
            // الموجة بتمتد لحد زرار التشغيل (فراغ 4 بس)، زي واتساب.
            final double trailing = Sizes.voicePlayButton + Space.u4;
            final double waveWidth =
                (width - leading - trailing).clamp(0.0, double.infinity);
            // clamp: على شاشة ضيقة أو سبليت العرض المتبقي ممكن يبقى سالب،
            // وSizedBox بعرض سالب بيرمي في الـlayout.


            Widget content(Duration at) {
              final Widget playButton = _VoicePlayButton(
                path: path,
                playing: playing,
                loading: loading,
                onToggle: onToggle,
                color: playColor,
              );
              return Row(
                children: <Widget>[
                  // وقت التشغيل: الأفاتار بيقعد مكانه حبة السرعة، ويرجع
                  // لما يقف — زي واتساب.
                  if (playing)
                    GestureDetector(
                      onTap: onCycleSpeed,
                      child: Container(
                        width: Sizes.voiceAvatarSize,
                        height: Sizes.voicePlayPillHeight,
                        alignment: AlignmentDirectional.center,
                        decoration: BoxDecoration(
                          // الحبة أفتح من الفقاعة شوية، بحد مدوّر واضح —
                          // زي واتساب (مش لون الثيم).
                          color: Colors.white.withValues(alpha: 0.10), // design-lint: ok (طبقة تفتيح فوق الفقاعة)
                          borderRadius: BorderRadius.circular(
                            context.radii.pill,
                          ),
                        ),
                        child: Text(
                          formatVoiceSpeed(speed),
                          // نفس لون الوقت وأيقونة التشغيل، مش أخضر.
                          style: context.typography.meta.copyWith(
                            color: playColor ?? context.colors.textPrimary,
                          ),
                        ),
                      ),
                    )
                  else if (avatar != null)
                    avatar!,
                  if (avatar != null || playing)
                    const SizedBox(width: Space.u8)
                  else ...<Widget>[
                    playButton,
                    const SizedBox(width: Space.u8),
                  ],
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        SizedBox(
                          height: Sizes.voiceWaveHeight,
                          child: Padding(
                            // فراغ صغير بين نقطة التقدم وأول عمود، زي واتساب.
                            padding: const EdgeInsetsDirectional.only(
                              start: Space.u4,
                            ),
                            child: _wave(context, waveWidth, at),
                          ),
                        ),
                        // مفيش فراغ بين الموجة والصف اللي تحتها: واتساب
                        // بيلزقهم، والارتفاع الزايد هو اللي كان بيكبّر الفقاعة.
                        // صف الميتا زي واتساب بالحرف (مقيس من لقطة حقيقية):
                        // وقت الرسالة والتك على بداية الصف، والمدة على طرفه
                        // التاني. في RTL ده معناه: الوقت يمين والمدة شمال —
                        // يعني كل واحد قصاد الحاجة اللي جنبه فوق.
                        SizedBox(
                          height: Sizes.voiceMetaRowHeight,
                          child: Row(
                            children: <Widget>[
                              meta,
                              Expanded(
                                child: Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: <Widget>[
                                      Text(
                                        // المدة الكلية ثابتة طول التشغيل —
                                        // واتساب مش بيعرض عدّاد هنا.
                                        formatVoiceDuration(seconds),
                                        // المدة بتتحرك كل ثانية أثناء
                                        // التشغيل: أرقام بعرض ثابت عشان
                                        // العرض ما يهزش.
                                        style: style.copyWith(
                                          fontFeatures: const <FontFeature>[
                                            FontFeature.tabularFigures(),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (avatar != null) ...<Widget>[
                    const SizedBox(width: Space.u8),
                    playButton,
                  ],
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
      ),
    );
  }

  /// موجات باهتة مكان الموجة الحقيقية لحد ما الملف يوصل.
  ///
  /// أيقونة واحدة كانت بتبان كأنها زرار أو رسالة خطأ؛ الأعمدة دي بتقول
  /// «صوت» من غير ما تدّعي إنها موجة مقاسة.
  Widget _placeholderWave(BuildContext context, double waveWidth) {
    const List<double> heights = <double>[
      Space.u4,
      Space.u8,
      Space.u12,
      Space.u6,
      Space.u10,
      Space.u16,
      Space.u6,
      Space.u2,
    ];
    final Color color = context.colors.textSecondary;
    // عدد الأعمدة على قد المساحة: ٨ أعمدة = ٥٦px ثابتة، وكانت بتفيض
    // (شريط أصفر) على فقاعة أضيق من كده.
    const double barStride = Space.u3 + Space.u4;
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
              borderRadius: BorderRadius.circular(Corners.small),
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
        // السحب للتنقل وقت التشغيل بس (وقت السكون السحب معناه رد).
        scrubbable: true,
        playedColor: wavePlayed,
        pendingColor: wavePending,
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
              playedColor: wavePlayed,
              pendingColor: wavePending,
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
          playedColor: wavePlayed,
          pendingColor: wavePending,
        );
      },
    );
  }
}

/// مدة الرسالة الصوتية بصيغة m:ss بأرقام عربية-هندية.
String formatVoiceDuration(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  return Ar.digits('$minutes:${rest.toString().padLeft(2, '0')}');
}

/// «1x» و«1.5x» و«2x» — زي واتساب، من غير «2.0x».
String formatVoiceSpeed(double speed) {
  // «1x» / «1.5x» / «2x» بس — مش «1.0x» ولا «2.0x»، وبأرقام لاتينية:
  // «١.٥x» بتتقري «1.0x» على الشاشة (الخمسة العربية-الهندية مدوّرة زي الصفر).
  if (speed == speed.roundToDouble()) return '${speed.round()}x';
  return '${speed.toStringAsFixed(1)}x';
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
    this.color,
  });

  final String path;
  final bool playing;
  final bool loading;
  final VoidCallback onToggle;

  /// لون الأيقونة: لون نص الفقاعة، لأن مفيش دايرة خلفها تدي تباين.
  final Color? color;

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
      // فحص من الكاش **من غير تنزيل**. قبل كده كان بينادي `_fileFor` اللي
      // بينزّل ملف الصوت لمجرد إن الفقاعة اترسمت — يعني فتح شات فيه عشر
      // رسايل صوتية كان ينزّل عشر ملفات على بيانات المستخدم من غير ما
      // يسمع ولا واحد فيهم. التنزيل بقى عند أول تشغيل (`_toggleVoice`
      // بيحمّل وبيوري حالة تحميل، وبيقول للمستخدم لو فشل).
      //
      // ملف مش موجود في الكاش = لسه ما اتنزّلش، مش «فشل»: مفيش داعي
      // لحالة إعادة المحاولة على الزر.
      await MediaCache.instance.lookup(path);
      failed = false;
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
    final Color foreground = widget.color ?? context.colors.textPrimary;
    final Widget child;
    if (widget.loading) {
      child = SizedBox(
        height: Sizes.iconSm,
        width: Sizes.iconSm,
        child: CircularProgressIndicator(
          strokeWidth: Sizes.borderWidth,
          color: foreground,
        ),
      );
    } else if (widget.playing) {
      // التشغيل أهم من حالة الفشل: لو بيعزف دلوقتي، الزر لازم يقول «وقّف».
      child = Icon(
        Icons.pause_rounded,
        size: Sizes.voicePlayGlyph,
        color: foreground,
      );
    } else if (_failed) {
      // فشل التحميل: بنعرض زرار التشغيل زي واتساب (مش أيقونة إعادة تحميل)
      // والدوس بيعيد المحاولة وينزّل ويشغّل. المستخدم شاف السهم الدائري
      // فافتكره زرار تشغيل معطوب، والزرار اللي بيوعد بالتشغيل هو الصح.
      child = Icon(
        Icons.play_arrow_rounded,
        size: Sizes.voicePlayGlyph,
        color: foreground,
      );
    } else {
      child = Icon(
        Icons.play_arrow_rounded,
        size: Sizes.voicePlayGlyph,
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
        // مفيش دايرة ولا تعبئة: مثلث عريان زي واتساب. الدايرة الخضرا
        // الكبيرة كانت هي اللي بتخلي الفقاعة أعلى وأثقل من واتساب.
        child: SizedBox(
          height: Sizes.voicePlayButton,
          width: Sizes.voicePlayButton,
          child: Center(child: child),
        ),
      ),
    );
  }
}


/// صورة المرسل جوه فقاعة الصوت، ومعاها شارة مايك صغيرة على حافتها.
///
/// واتساب بيحطها في الفقاعات الواردة، والشارة بتقول «ده صوت» من غير ما
/// تاخد مساحة من الموجة.
class VoiceSenderAvatar extends StatelessWidget {
  const VoiceSenderAvatar({
    super.key,
    required this.child,
    required this.badgeColor,
    this.badgeIconColor,
  });

  /// الصورة نفسها (UserAvatar عندنا).
  final Widget child;

  /// لون الشارة = لون الفقاعة، فتبان كأنها مقطوعة من الصورة.
  final Color badgeColor;

  /// لون أيقونة المايك (واتساب: #53BDEB).
  final Color? badgeIconColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: Sizes.voiceAvatarSize,
      height: Sizes.voiceAvatarSize,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          child,
          PositionedDirectional(
            start: -2,
            bottom: -2,
            child: Container(
              width: Sizes.voiceMicBadge,
              height: Sizes.voiceMicBadge,
              decoration: BoxDecoration(
                color: badgeColor,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.mic,
                size: Sizes.voiceMicGlyph,
                color: badgeIconColor ?? context.colors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
