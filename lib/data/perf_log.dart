import 'dart:async';
import 'dart:convert';

import 'perf_flush_stub.dart'
    if (dart.library.js_interop) 'perf_flush_web.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// قياسات بسيطة للسرعة: إقلاع بارد، فتح شات، ومن الإرسال لحد التأكيد.
///
/// ليه؟ عشان نقدر نقول "النسخة دي أسرع" برقم مش بإحساس. القياسات
/// بتتخزن آخر 100 قياس على الجهاز، وبتطلع في وضع التطوير بس — مفيش أي
/// حاجة بتترفع للسيرفر.
/// تشغيل سجل القياسات في نسخة release.
///
/// البناء العادي بيطبع في وضع التطوير بس. لما نبني بـ
/// `--dart-define=PERF_TRACE=true` (زي جوب القياس على المحاكي) بنطبع
/// كمان في release، عشان الأرقام تطلع من نفس النسخة اللي المستخدم بياخدها.
const bool kPerfTrace = bool.fromEnvironment('PERF_TRACE');

class PerfLog {
  PerfLog._();

  static const int _max = 100;
  static const String _key = 'perf_v1';
  static const String _bootsKey = 'perf_boots_v1';
  static const String _recordedKey = 'perf_boots_recorded_v1';

  /// لحظة بداية التشغيل — بتتسجل أول سطر في main عشان كل القياسات
  /// تبدأ من نفس النقطة، مش من أول مرة الكلاس ده بيتحمّل.
  static DateTime? _bootStart;

  /// بتبدأ عدّاد الإقلاع (بتتنادى مرة واحدة في أول main).
  ///
  /// وبتعدّ **العيّنة المتوقعة**: كل تشغيل لازم يسيب `cold_start` واحد.
  /// العدّ بينكتب على القرص **فورًا** (مش مع الدفعة) عشان يعيش لو الصفحة
  /// اتعملها reload قبل أي flush — وإلا العيّمة المفقودة كانت هتختفي هي
  /// وكمان الدليل عليها.
  static void beginBoot(DateTime at) {
    _bootStart = at;
    installPerfFlushHook(() => unawaited(flush()));
    unawaited(_noteBootExpected());
  }

  static Future<void> _noteBootExpected() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final int boots = (prefs.getInt(_bootsKey) ?? 0) + 1;
      final int recorded = prefs.getInt(_recordedKey) ?? 0;
      // التقرير عن **التشغيل اللي فات**: لو المتوقع أكبر من المسجل، العيّنة
      // دي ضاعت في السكوت — وده نفسه عيب يتفلّج، مش حاجة تتفسّر.
      if (boots - 1 > recorded) {
        await _writeNow(<String, dynamic>{
          'name': 'boot_samples_missing',
          'ms': (boots - 1) - recorded,
          'at': DateTime.now().toIso8601String(),
        });
      }
      await prefs.setInt(_bootsKey, boots);
    } catch (_) {
      // القياس مش حرج
    }
  }

  /// قياسات الإقلاع بتتكتب **فورًا**: عيّنة واحدة لكل تشغيل، ولو ضاعت
  /// (reload قبل الدفعة) الرقم كله بيبقى مبني على جزء من العيّنات.
  static bool _isBootMetric(String name) =>
      name == 'cold_start' || name.startsWith('boot_');

  /// بتسجل مرحلة من مراحل الإقلاع: المللي ثانية من بداية التشغيل.
  static Future<void> mark(String name) {
    final start = _bootStart;
    if (start == null) return Future<void>.value();
    return record(name, DateTime.now().difference(start).inMilliseconds);
  }

  /// قياسات لسه ما اتكتبتش على القرص.
  ///
  /// `SharedPreferences` هنا ملف واحد لكل المفاتيح، وكل `setString` بيعيد
  /// كتابته + fsync. الملف ده شايل كاش الرسايل (ميجابايت)، والقياسات
  /// بتيجي مع كل فتح شات وكل إيصال — فكتابة قياس واحد كانت بتعيد كتابة
  /// الملف كله وتزاحم حفظ الكاش على نفس الملف. بقى القياس بيتخزن في
  /// الذاكرة ويتكتب مرة كل [flushDelay] أو عند [flush].
  static final List<Map<String, dynamic>> _pending =
      <Map<String, dynamic>>[];
  static Timer? _flushTimer;
  static Future<void>? _flushing;

  /// كل قد إيه بنكتب المعلّق. الكتابة نفسها بتحصل عند أول قياس بعد المدة.
  static const Duration flushDelay = Duration(seconds: 20); // design-lint: ok (تجميع كتابة، مش حركة)

  /// تست: مدة أقصر عشان نغطّي مسار التجميع من غير انتظار ٢٠ ثانية.
  @visibleForTesting
  static Duration debugFlushDelay = flushDelay;

  /// تست: خلّي `record` يمشي على مسار التجميع حتى في وضع التطوير.
  @visibleForTesting
  static bool debugDeferWrites = false;

  /// بيسجل قياس واحد بالمللي ثانية.
  static Future<void> record(String name, int ms) async {
    if (kDebugMode || kPerfTrace) debugPrint('[perf] $name: ${ms}ms');
    _pending.add(<String, dynamic>{
      'name': name,
      'ms': ms,
      'at': DateTime.now().toIso8601String(),
    });
    if (_pending.length > _max) {
      _pending.removeRange(0, _pending.length - _max);
    }
    // في وضع التطوير والتستات بنكتب فورًا: التستات بتقرا `perf_v1` على طول.
    // [debugDeferWrites] بيخلّي التست يمشي على مسار التجميع نفسه.
    if (kDebugMode && !debugDeferWrites) return flush();
    // قياسات الإقلاع استثناء: عيّنة واحدة، ولو استنت في الدفعة ضاعت مع
    // أي reload قبل الـflush.
    if (_isBootMetric(name)) {
      if (name == 'cold_start') unawaited(_noteBootRecorded());
      return flush();
    }
    _flushTimer ??= Timer(debugFlushDelay, () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  static Future<void> _noteBootRecorded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_recordedKey, (prefs.getInt(_recordedKey) ?? 0) + 1);
    } catch (_) {
      // القياس مش حرج
    }
  }

  /// بيكتب قياس واحد على القرص فورًا (بيتخطى الدفعة).
  static Future<void> _writeNow(Map<String, dynamic> entry) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final list = <Map<String, dynamic>>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) list.add(Map<String, dynamic>.from(item));
          }
        }
      }
      list.add(entry);
      final trimmed = list.length > _max ? list.sublist(list.length - _max) : list;
      await prefs.setString(_key, jsonEncode(trimmed));
    } catch (_) {
      // القياس مش حرج
    }
  }

  /// بيكتب المعلّق على القرص دلوقتي (بيتنادى عند `paused` كمان).
  static Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    final Future<void>? running = _flushing;
    if (running != null) await running;
    if (_pending.isEmpty) return;
    final Future<void> job = _writePending();
    _flushing = job;
    try {
      await job;
    } finally {
      if (identical(_flushing, job)) _flushing = null;
    }
  }

  static Future<void> _writePending() async {
    // الدفعة بتتشال من المعلّق **قبل** أي `await`: أي قياس بيتسجل أثناء
    // الكتابة بيفضل في `_pending` للدفعة اللي بعدها، بدل ما يتمسح من غير
    // ما يتكتب.
    final List<Map<String, dynamic>> batch =
        List<Map<String, dynamic>>.from(_pending);
    _pending.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      final list = <Map<String, dynamic>>[];
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          for (final item in decoded) {
            if (item is Map) list.add(Map<String, dynamic>.from(item));
          }
        }
      }
      list.addAll(batch);
      final trimmed = list.length > _max ? list.sublist(list.length - _max) : list;
      await prefs.setString(_key, jsonEncode(trimmed));
    } catch (_) {
      // القياس مش حرج: بنرجّع الدفعة للمعلّق وبنحاول في اللي بعدها.
      _pending.insertAll(0, batch);
    }
  }

  /// عدد قنوات الـ realtime المفتوحة دلوقتي — بيتطبع في وضع القياس بس.
  ///
  /// الباقة المجانية في Supabase ليها سقف اتصالات متزامنة، وكل قناة
  /// زيادة على المستخدم بتقرّبنا منه. الرقم ده بيخلّينا نشوف الكمون
  /// الحقيقي بدل التخمين.
  static void channels(String tag) {
    if (!kPerfTrace) return;
    try {
      final n = Supabase.instance.client.getChannels().length;
      debugPrint('[perf] channels_$tag: ${n}ms');
    } catch (_) {
      // مش حرج
    }
  }

  /// كل القياسات المخزنة (الأحدث الأول).
  ///
  /// **من القرص بس**: في الإنتاج القياسات بتتجمّع ٢٠ ثانية قبل ما تتكتب،
  /// فآخر ٢٠ ثانية مش هتظهر هنا. للتشخيص على الجهاز استخدم [flush] الأول
  /// (أو اقرا اللوج نفسه: `[perf] …` بيطبع فورًا في وضع القياس).
  static Future<List<Map<String, dynamic>>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <Map<String, dynamic>>[];
      final list = <Map<String, dynamic>>[];
      for (final item in decoded) {
        if (item is Map) list.add(Map<String, dynamic>.from(item));
      }
      return list.reversed.toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  /// متوسط زمن نوع معين (null لو مفيش قياسات).
  static Future<int?> average(String name) async {
    final items = await all();
    final values = <int>[
      for (final item in items)
        if (item['name'] == name && item['ms'] is num) (item['ms'] as num).toInt(),
    ];
    if (values.isEmpty) return null;
    final total = values.reduce((a, b) => a + b);
    return (total / values.length).round();
  }
}

/// زمن الفريم الفعلي حول حدث معيّن (إيصال قراءة، ثانية تسجيل…).
///
/// عدّاد إعادة البناء جوّا الكود بيقول «الشات ما اتبناش»، لكن ده مش نفس
/// حاجة زي «الفريم خلص في وقته». اللي بيحسّه المستخدم هو
/// `build + raster` للفريم، وده اللي بيتقاس هنا من
/// `SchedulerBinding` مباشرة.
///
/// بيسجل **بس** الفريمات اللي عدّت ميزانية ١٢٠Hz (٨ مللي): اللوج بيسع
/// ١٠٠ قياس، وتسجيل كل فريم كان هيمسح أي حاجة تانية.
class PerfFrames {
  PerfFrames._();

  /// ميزانية الإطار على ١٢٠Hz. الفريم اللي يعديها هو التقطيعة.
  static const double budgetMs = 8.0;

  static bool _installed = false;
  static final List<FrameTiming> _recent = <FrameTiming>[];

  static void _ensureInstalled() {
    if (_installed) return;
    if (!kDebugMode && !kPerfTrace) return;
    _installed = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  static void _onTimings(List<FrameTiming> timings) {
    _recent.addAll(timings);
    if (_recent.length > 120) {
      _recent.removeRange(0, _recent.length - 120);
    }
  }

  /// بيسجّل أسوأ فريم في آخر ١٢٠ فريم (≈ثانية على ١٢٠Hz) — بس لو عدّى
  /// [budgetMs].
  static Future<void> jank(String name) async {
    _ensureInstalled();
    if (_recent.isEmpty) return;
    double worst = 0;
    for (final FrameTiming timing in _recent) {
      final double ms =
          (timing.buildDuration + timing.rasterDuration).inMicroseconds /
              1000.0;
      if (ms > worst) worst = ms;
    }
    if (worst <= budgetMs) return;
    await PerfLog.record(name, worst.round());
  }
}

