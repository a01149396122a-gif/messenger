import 'dart:convert';

import 'package:flutter/foundation.dart';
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

  /// لحظة بداية التشغيل — بتتسجل أول سطر في main عشان كل القياسات
  /// تبدأ من نفس النقطة، مش من أول مرة الكلاس ده بيتحمّل.
  static DateTime? _bootStart;

  /// بتبدأ عدّاد الإقلاع (بتتنادى مرة واحدة في أول main).
  static void beginBoot(DateTime at) => _bootStart = at;

  /// بتسجل مرحلة من مراحل الإقلاع: المللي ثانية من بداية التشغيل.
  static Future<void> mark(String name) {
    final start = _bootStart;
    if (start == null) return Future<void>.value();
    return record(name, DateTime.now().difference(start).inMilliseconds);
  }

  /// علامة خطوة إقلاع من غير أي كتابة على القرص.
  ///
  /// `record` بيكتب في SharedPreferences، وستة كتابات جوه مسار الإقلاع
  /// بتتقاس عليهم السرعة نفسها. دي بتطبع في لوج البناء اللي فيه
  /// PERF_TRACE بس، فبتدينا رقم لكل خطوة من غير ما نبطّأ الإقلاع.
  static void step(String name) {
    if (!kPerfTrace) return;
    final start = _bootStart;
    if (start == null) return;
    debugPrint(
      '[perf] $name: ${DateTime.now().difference(start).inMilliseconds}ms',
    );
  }

  /// بيسجل قياس واحد بالمللي ثانية.
  static Future<void> record(String name, int ms) async {
    if (kDebugMode || kPerfTrace) debugPrint('[perf] $name: ${ms}ms');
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
      list.add(<String, dynamic>{
        'name': name,
        'ms': ms,
        'at': DateTime.now().toIso8601String(),
      });
      final trimmed = list.length > _max ? list.sublist(list.length - _max) : list;
      await prefs.setString(_key, jsonEncode(trimmed));
    } catch (_) {
      // القياس مش حرج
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

