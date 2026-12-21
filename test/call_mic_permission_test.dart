import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_screen.dart';
import 'package:messenger/features/calls/call_service.dart';

/// إذن المايك في المكالمة: بيتطلب في اللحظة اللي الصوت بيبدأ فيها، مش
/// أبدًا (زي ما كان بيحصل) ومش على شاشة الرنين.
void main() {
  test('المكالمة الصادرة: الإذن بيتطلب قبل ما الصوت يبدأ', () {
    expect(micNeededAt(CallPhase.outgoing), isTrue);
  });

  test('بعد الرد (أو قبول من إشعار): الإذن بيتطلب وقت الاتصال', () {
    expect(micNeededAt(CallPhase.connecting), isTrue);
  });

  test('وهي بترن: مفيش حوار إذن على شاشة الرنين', () {
    expect(micNeededAt(CallPhase.incoming), isFalse);
  });

  test('المكالمة الجارية والمنتهية: مفيش طلب جديد', () {
    expect(micNeededAt(CallPhase.active), isFalse);
    expect(micNeededAt(CallPhase.ended), isFalse);
    expect(micNeededAt(CallPhase.idle), isFalse);
  });

  test('رسالة فشل المايك بتقول السبب للمستخدم', () {
    final message = CallService.startErrorMessage(
      Exception('NotAllowedError: Permission denied'),
    );
    expect(message, contains('ميكروفون'));
  });
}
