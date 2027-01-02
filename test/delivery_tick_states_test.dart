import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/background_delivery_reporter.dart';
import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/domain/models/message.dart';

/// العلامة اللي عبدالله شافها غلط: ✓ واحدة بعد ما الطرف التاني استلم.
///
/// التست ده بيثبت الحالتين اللي العيب كان بينهم:
///   - المستقبِل ما بلّغش  → السقف صفر → ✓ واحدة.
///   - المستقبِل بلّغ      → السقف عدّى الرسالة → ✓✓ رمادية.
void main() {
  group('حالات العلامة الأربعة', () {
    test('ساعة: الرسالة لسه محلية', () {
      expect(
        deliveryStateOf(
          localStatus: MessageStatus.sending,
          seq: localSeqFloor + 1,
          deliveredCeiling: 0,
          readCeiling: 0,
        ),
        DeliveryState.pending,
      );
    });

    test('✓ واحدة: السيرفر حفظها والمستقبِل ما بلّغش', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 0,
          readCeiling: 0,
        ),
        DeliveryState.sent,
      );
    });

    test('✓✓ رمادية: بلاغ التسليم عدّى رقم الرسالة', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 7,
          readCeiling: 0,
        ),
        DeliveryState.delivered,
      );
    });

    test('✓✓ زرقاء: القراءة عدّت رقم الرسالة', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 7,
          readCeiling: 7,
        ),
        DeliveryState.read,
      );
    });

    test('قرأ ⟹ استلم: قراءة أعلى من التسليم بترفع الاتنين', () {
      expect(
        deliveryStateOf(
          localStatus: null,
          seq: 7,
          deliveredCeiling: 0,
          readCeiling: 9,
        ),
        DeliveryState.read,
      );
    });
  });

  group('BackgroundDeliveryReporter', () {
    setUp(() => BackgroundDeliveryReporter.debugSend = null);
    tearDown(() => BackgroundDeliveryReporter.debugSend = null);

    test('بيبلّغ بنفس chatId و seq اللي في حمولة الإشعار', () async {
      final calls = <String>[];
      final reporter = BackgroundDeliveryReporter(
        send: (String chatId, int seq) async {
          calls.add('$chatId:$seq');
          return null;
        },
      );

      expect(await reporter.report('chat-1', 12), isTrue);
      expect(calls, <String>['chat-1:12']);
    });

    test('حمولة من غير seq: مفيش بلاغ برقم مجهول', () async {
      var calls = 0;
      final reporter = BackgroundDeliveryReporter(
        send: (String chatId, int seq) async {
          calls += 1;
          return null;
        },
      );

      expect(await reporter.report('chat-1', null), isFalse);
      expect(await reporter.report('chat-1', 0), isFalse);
      expect(await reporter.report('', 5), isFalse);
      expect(calls, 0);
    });

    test('فشل الشبكة مش بيوقف الإشعار ومش بيرمي', () async {
      final reporter = BackgroundDeliveryReporter(
        send: (String chatId, int seq) async => throw StateError('offline'),
      );
      expect(await reporter.report('chat-1', 3), isFalse);
    });

    test('الخطّاف بيستبدل النداء الحقيقي', () async {
      String? seen;
      BackgroundDeliveryReporter.debugSend = (String chatId, int seq) async {
        seen = '$chatId/$seq';
        return null;
      };
      expect(
        await BackgroundDeliveryReporter.instance.report('chat-9', 4),
        isTrue,
      );
      expect(seen, 'chat-9/4');
    });
  });
}
