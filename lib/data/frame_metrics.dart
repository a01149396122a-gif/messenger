import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import 'perf_log.dart';

/// قياس الفريمات والذاكرة على الجهاز نفسه (PERF_TRACE بس).
///
/// ليه جوه التطبيق مش من برّه؟ لأن Flutter بيرسم على الـGPU من غير
/// ViewRootImpl، فأدوات أندرويد (gfxinfo / SurfaceFlinger --latency) مش
/// شايفة فريمات Flutter الحقيقية. الـengine عنده الأرقام دي بالظبط
/// (build + raster لكل فريم)، فبنسجلها ونطبع ملخص كل ثانيتين.
///
/// السطور اللي بتطلع:
///   [perf] frames win_ms=2000 n=118 avg_build=1.20 p90_build=2.10 ...
///   [perf] rss kb=180432
///
/// «janky» = فريم build أو raster عدّى 16.7ms (أكتر من فريم واحد على
/// شاشة 60Hz) — نفس تعريف الإطار المتأخر اللي المستخدم بيحسه.
class FrameMetrics {
  FrameMetrics._();

  static bool _on = false;
  static Timer? _rssTimer;

  static final List<int> _build = <int>[];
  static final List<int> _raster = <int>[];
  static int _totalFrames = 0;
  static int _totalJanky = 0;
  static DateTime _windowStart = DateTime.now();

  static const int _frameBudgetUs = 16700;

  static void start() {
    if (!kPerfTrace || _on) return;
    _on = true;
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
    _rssTimer ??= Timer.periodic(
      const Duration(seconds: 30), // design-lint: ok (مؤقت أو مهلة، مش حركة)
      (_) => _logRss(),
    );
    debugPrint('[perf] frame_metrics on');
  }

  static void stop() {
    if (!_on) return;
    _on = false;
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    _rssTimer?.cancel();
    _rssTimer = null;
  }

  static void _onTimings(List<FrameTiming> timings) {
    for (final t in timings) {
      final b = t.buildDuration.inMicroseconds;
      final r = t.rasterDuration.inMicroseconds;
      _build.add(b);
      _raster.add(r);
      _totalFrames++;
      if (b > _frameBudgetUs || r > _frameBudgetUs) _totalJanky++;
    }
    final now = DateTime.now();
    if (now.difference(_windowStart).inMilliseconds >= 2000) {
      _flush(now);
    }
  }

  static void _flush(DateTime now) {
    final winMs = now.difference(_windowStart).inMilliseconds;
    _windowStart = now;
    if (_build.isEmpty) {
      debugPrint('[perf] frames win_ms=$winMs n=0 total_n=$_totalFrames '
          'total_janky=$_totalJanky');
      return;
    }
    final janky = _countJanky();
    final pct = 100.0 * janky / _build.length;
    debugPrint(
      '[perf] frames win_ms=$winMs n=${_build.length} '
      'avg_build=${_avg(_build)} p90_build=${_p90(_build)} '
      'max_build=${_max(_build)} '
      'avg_raster=${_avg(_raster)} p90_raster=${_p90(_raster)} '
      'max_raster=${_max(_raster)} '
      'janky=$janky janky_pct=${pct.toStringAsFixed(1)} '
      'total_n=$_totalFrames total_janky=$_totalJanky',
    );
    _build.clear();
    _raster.clear();
  }

  static int _countJanky() {
    var n = 0;
    for (var i = 0; i < _build.length; i++) {
      if (_build[i] > _frameBudgetUs || _raster[i] > _frameBudgetUs) n++;
    }
    return n;
  }

  static String _avg(List<int> v) =>
      (v.fold<int>(0, (a, b) => a + b) / v.length / 1000).toStringAsFixed(2);

  static String _p90(List<int> v) {
    final sorted = List<int>.of(v)..sort();
    final i = ((sorted.length - 1) * 0.9).round();
    return (sorted[i] / 1000).toStringAsFixed(2);
  }

  static String _max(List<int> v) =>
      (v.reduce((a, b) => a > b ? a : b) / 1000).toStringAsFixed(2);

  static void _logRss() {
    try {
      final kb = ProcessInfo.currentRss ~/ 1024;
      debugPrint('[perf] rss kb=$kb');
    } catch (_) {
      // مش حرج
    }
  }
}
