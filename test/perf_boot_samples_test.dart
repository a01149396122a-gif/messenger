// عيّنات الإقلاع لازم تعيش: القياس بيتخزن في الذاكرة ويتكتب دفعة واحدة بعد
// ٢٠ ثانية، وأي reload للصفحة قبل كده كان بيمسح العيّنة — فمعدل الإقلاع
// بقى محسوب على جزء من الريلودات بس (٣ من ٦ في القياس على ٣٤٠).
//
// الحارس ده بيثبت: (١) قياسات الإقلاع بتتكتب فورًا، (٢) العدّاد بيفلّج
// العيّنات المفقودة بنفسه في التشغيل اللي بعده.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/perf_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<List<Map<String, dynamic>>> _entries() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('perf_v1');
  if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
  final List<dynamic> decoded = jsonDecode(raw) as List<dynamic>;
  return <Map<String, dynamic>>[
    for (final dynamic item in decoded)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PerfLog.debugDeferWrites = true;
    PerfLog.debugFlushDelay = const Duration(seconds: 30);
  });

  tearDown(() async {
    PerfLog.debugDeferWrites = false;
    PerfLog.debugFlushDelay = PerfLog.flushDelay;
    await PerfLog.flush();
  });

  test('cold_start بيتكتب فورًا حتى مع التجميع', () async {
    await PerfLog.record('cold_start', 131);

    // من غير أي flush ولا انتظار: العيّنة لازم تكون على القرص.
    final List<Map<String, dynamic>> stored = await _entries();
    expect(
      stored.map((Map<String, dynamic> e) => e['name']),
      contains('cold_start'),
      reason: 'عيّنة الإقلاع استنت في الدفعة وضاعت مع الـreload',
    );
  });

  test('boot_list بيتكتب فورًا كمان', () async {
    await PerfLog.record('boot_list', 584);
    expect(
      (await _entries()).map((Map<String, dynamic> e) => e['name']),
      contains('boot_list'),
    );
  });

  test('القياسات العادية لسه بتتجمّع', () async {
    await PerfLog.record('chat_open', 500);
    expect(await _entries(), isEmpty,
        reason: 'القياسات العادية المفروض تتجمّع مش تتكتب فورًا');
  });

  test('العيّنات المفقودة بتتفلّج في التشغيل اللي بعده', () async {
    // ٣ تشغيلات متوقعة، عيّنة واحدة بس اتسجلت.
    SharedPreferences.setMockInitialValues(<String, Object>{
      'perf_boots_v1': 3,
      'perf_boots_recorded_v1': 1,
    });

    PerfLog.beginBoot(DateTime.now());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    final List<Map<String, dynamic>> stored = await _entries();
    final Map<String, dynamic>? missing = stored
        .where((Map<String, dynamic> e) => e['name'] == 'boot_samples_missing')
        .firstOrNull;
    expect(missing, isNotNull, reason: 'العيّنات المفقودة ما اتفلجتش');
    expect(missing!['ms'], 2, reason: 'الفرق ٣ متوقع − ١ مسجل = ٢');

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('perf_boots_v1'), 4, reason: 'عدّاد التشغيلات ما زادش');
  });

  test('لو مفيش عيّنات ضايعة مفيش تفليج', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'perf_boots_v1': 2,
      'perf_boots_recorded_v1': 2,
    });

    PerfLog.beginBoot(DateTime.now());
    await Future<void>.delayed(const Duration(milliseconds: 30));

    expect(
      (await _entries()).map((Map<String, dynamic> e) => e['name']),
      isNot(contains('boot_samples_missing')),
    );
  });
}
