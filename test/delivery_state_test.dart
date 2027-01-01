// عطل: علامة الرسالة الجديدة بتفضل ✓ واحدة رمادية حتى بعد ما الطرف التاني
// يقرا (السيرفر بيرجّع ceiling = ٧١ والرسالة seq = ٧٠).
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/message_delivery.dart';
import 'package:messenger/domain/models/message.dart';

void main() {
  test('seq ٧٠ مع ceiling قراءة ٧١ = ✓✓ مقروءة', () {
    final state = deliveryStateOf(
      localStatus: null,
      seq: 70,
      deliveredCeiling: 71,
      readCeiling: 71,
    );
    expect(state, DeliveryState.read);
  });

  test('seq ٧٠ مع ceiling قراءة ٦٩ = ✓ واحدة (لسه ما اتقرتش)', () {
    expect(
      deliveryStateOf(
        localStatus: null,
        seq: 70,
        deliveredCeiling: 70,
        readCeiling: 69,
      ),
      DeliveryState.delivered,
    );
  });

  test('الرسالة اللي عدّت الـceiling بمرسالة واحدة بس', () {
    expect(
      deliveryStateOf(
        localStatus: null,
        seq: 71,
        deliveredCeiling: 70,
        readCeiling: 70,
      ),
      DeliveryState.sent,
    );
  });

  test('رسالة لسه محلية = ساعة مش ✓', () {
    expect(
      deliveryStateOf(
        localStatus: MessageStatus.sending,
        seq: localSeqFloor + 3,
        deliveredCeiling: 999,
        readCeiling: 999,
      ),
      DeliveryState.pending,
    );
  });

  test('seq محلي من غير localStatus (نسخة كاش) مايتحسبش «اتبعتت»', () {
    // ده العيب الكامن: الكاش بيرجّع الرسالة بـ seq محلي و localStatus
    // متمسحش، فكانت بتتعرض ✓ واحدة للأبد ومفيش ceiling بيوصلها.
    expect(
      deliveryStateOf(
        localStatus: null,
        seq: localSeqFloor + 7,
        deliveredCeiling: 71,
        readCeiling: 71,
      ),
      // «مش اتبعتت» مش معناها «بتتبعت»: الحالة مجهولة، والشاشة بتعرض
      // الوقت من غير أيقونة بدل ساعة كاذبة.
      DeliveryState.unknown,
    );
  });

  test('السقفين متسقين: قرأ ⟹ استلم', () {
    // إشارة قراءة وصلت قبل إشارة تسليم: مانعرضش حالة أقل من الحقيقة.
    expect(
      deliveryStateOf(
        localStatus: null,
        seq: 5,
        deliveredCeiling: 0,
        readCeiling: 9,
      ),
      DeliveryState.read,
    );
  });

  test('فشل الإرسال ليه علامته', () {
    expect(
      deliveryStateOf(
        localStatus: MessageStatus.failed,
        seq: localSeqFloor + 1,
        deliveredCeiling: 0,
        readCeiling: 0,
      ),
      DeliveryState.failed,
    );
  });
}
