// تغطية مسار تجميع القياسات (اللي بيشتغل في الإنتاج بس): القياس بيتخزن
// في الذاكرة ويتكتب على القرص دفعة واحدة بعد المدة، وأي قياس بيتسجل
// أثناء الكتابة ما بيضيعش.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/perf_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<List<Map<String, dynamic>>> _stored() async {
  final prefs = await SharedPreferences.getInstance();
  final raw = prefs.getString('perf_v1');
  if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
  final decoded = await PerfLog.all();
  return decoded;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    PerfLog.debugDeferWrites = true;
    PerfLog.debugFlushDelay = const Duration(milliseconds: 20);
  });

  tearDown(() async {
    PerfLog.debugDeferWrites = false;
    PerfLog.debugFlushDelay = PerfLog.flushDelay;
    await PerfLog.flush();
  });

  test('القياسات بتتجمّع في الذاكرة وبتتكتب مرة واحدة', () async {
    await PerfLog.record('a', 10);
    await PerfLog.record('b', 20);

    // قبل الدفعة: مفيش حاجة على القرص.
    expect((await _stored()), isEmpty,
        reason: 'القياس اتكتب على القرص فورًا — التجميع مش شغال');

    await Future<void>.delayed(const Duration(milliseconds: 80));
    final List<Map<String, dynamic>> stored = await _stored();
    expect(stored.length, 2);
    expect(stored.map((Map<String, dynamic> e) => e['name']), containsAll(<String>['a', 'b']));
  });

  test('قياس بيتسجل أثناء الكتابة ما بيضيعش', () async {
    await PerfLog.record('first', 1);
    // بنبدأ الكتابة، وبنسجل قياس تاني في نفس اللحظة.
    final Future<void> flushing = PerfLog.flush();
    await PerfLog.record('during', 2);
    await flushing;
    // الدفعة اللي بعدها بتمسك اللي اتسجل أثناء الكتابة.
    await PerfLog.flush();

    final List<Map<String, dynamic>> stored = await _stored();
    expect(
      stored.map((Map<String, dynamic> e) => e['name']),
      containsAll(<String>['first', 'during']),
      reason: 'قياس اتسجل أثناء الكتابة اتمسح من غير ما يتكتب',
    );
  });
}
