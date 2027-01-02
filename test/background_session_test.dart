import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/background_delivery_reporter.dart';

/// بلاغ التسليم من الـisolate الخلفي.
///
/// مهم: الـisolate **مبيجدّدش الجلسة**. `recoverSession` بيصرف الـrefresh
/// token، وSupabase بيدوّره مع كل تجديد — فتجديد من الـisolate بيلغي جلسة
/// التطبيق الرئيسية والمستخدم يلاقي نفسه خارج الحساب. والبلاغ نفسه بقى مش
/// أساسي: السيرفر بيسجّل التسليم وقت قبول FCM (`mark_delivered_server`).
void main() {
  tearDown(() => BackgroundDeliveryReporter.debugSend = null);

  test('حمولة من غير seq ما بتبعتش بلاغ', () async {
    int calls = 0;
    BackgroundDeliveryReporter.debugSend = (String chatId, int seq) async {
      calls++;
      return null;
    };
    final BackgroundDeliveryReporter reporter = BackgroundDeliveryReporter();
    expect(await reporter.report('chat-1', null), isFalse);
    expect(await reporter.report('chat-1', 0), isFalse);
    expect(await reporter.report('', 5), isFalse);
    expect(calls, 0, reason: 'مفيش نداء من غير chatId وseq صالحين');
  });

  test('فشل الإرسال بيرجع false — مش نجاح كداب', () async {
    BackgroundDeliveryReporter.debugSend = (String chatId, int seq) async {
      throw StateError('no_session');
    };
    final BackgroundDeliveryReporter reporter = BackgroundDeliveryReporter();
    expect(await reporter.report('chat-1', 7), isFalse);
  });

  test('النجاح بيرجع true', () async {
    BackgroundDeliveryReporter.debugSend = (String chatId, int seq) async {
      return null;
    };
    final BackgroundDeliveryReporter reporter = BackgroundDeliveryReporter();
    expect(await reporter.report('chat-1', 7), isTrue);
  });
}
