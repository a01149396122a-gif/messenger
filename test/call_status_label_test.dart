import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_history_screen.dart';
import 'package:messenger/features/calls/call_models.dart';

/// نص حالة المكالمة بيتحدد من **الحالة** الأول، وبعدها سبب النهاية.
///
/// قبل الإصلاح: `endReason == 'canceled'` كان بيتقرا قبل الحالة، فأي
/// مكالمة اتصلت وخلصت وسبب نهايتها canceled كانت تطلع «ألغيتها» بالأحمر —
/// سجل كله فايت وهو فيه مكالمات واردة وصادرة (اتشافت في الفحص).
///
/// flutter test test/call_status_label_test.dart

CallSession _call({
  required CallStatus status,
  String? endReason,
}) =>
    CallSession(
      id: 'c1',
      chatId: 'chat-1',
      callerId: 'me',
      calleeId: 'peer',
      status: status,
      startedAt: DateTime(2026, 12, 25, 10, 30),
      endReason: endReason,
    );

void main() {
  test('مكالمة صادرة خلصت: «مكالمة صادرة» حتى لو endReason canceled', () {
    final CallSession call =
        _call(status: CallStatus.ended, endReason: 'canceled');
    expect(callStatusLabel(call, true), 'مكالمة صادرة');
  });

  test('مكالمة واردة خلصت: «مكالمة واردة»', () {
    final CallSession call =
        _call(status: CallStatus.accepted, endReason: 'canceled');
    expect(callStatusLabel(call, false), 'مكالمة واردة');
  });

  test('متصل لغى قبل الرد: «ألغيتها» (السلوك القديم محفوظ)', () {
    final CallSession call =
        _call(status: CallStatus.missed, endReason: 'canceled');
    expect(callStatusLabel(call, true), 'ألغيتها');
  });

  test('متصل محدش رد: «مكالمة صادرة بدون رد»', () {
    final CallSession call = _call(status: CallStatus.missed);
    expect(callStatusLabel(call, true), 'مكالمة صادرة بدون رد');
  });

  test('مكالمة واردة مجتش: «مكالمة فائتة»', () {
    final CallSession call =
        _call(status: CallStatus.missed, endReason: 'canceled');
    expect(callStatusLabel(call, false), 'مكالمة فائتة');
  });
}
