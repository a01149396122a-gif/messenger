// OUTBOX-003: خطأ شبكة متكرر في المصالحة ما يحوّلش رسالة مصيرها مجهول
// لعلامة «فشلت».
//
// الحالة الأصلية: `_reconcilePending` كان بيعدّ أي استثناء من
// `fetchByClientMsgId` «مرة»، وبعد ٣ كان بيعمل `_markOutgoing(failed)`.
// يعني عطل شبكة — أسوأ سيناريو ممكن — كان بيحرق رسالة ممكن تكون وصلت.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/reconcile_policy.dart';

void main() {
  group('قرار المصالحة', () {
    test('خطأ شبكة واحد: تستنى، مفيش عدّ', () {
      expect(
        reconcileDecision(
          error: true,
          serverSaysMissing: false,
          inOutbox: false,
          previousMisses: 0,
        ),
        ReconcileAction.keepWaiting,
      );
    });

    test('خطأ شبكة متكرر (٥ مرات): لسه بتستنى', () {
      for (var misses = 0; misses < 5; misses++) {
        expect(
          reconcileDecision(
            error: true,
            serverSaysMissing: false,
            inOutbox: false,
            previousMisses: misses,
          ),
          ReconcileAction.keepWaiting,
          reason: 'خطأ الشبكة مش إجابة مهما تكرر (المرة ${misses + 1})',
        );
      }
    });

    test('السيرفر قال «مش موجودة» مرة واحدة: لسه بتستنى (سباق وصول)', () {
      expect(
        reconcileDecision(
          error: false,
          serverSaysMissing: true,
          inOutbox: false,
          previousMisses: 0,
        ),
        ReconcileAction.keepWaiting,
      );
    });

    test('السيرفر قال «مش موجودة» ٣ مرات: فشلت', () {
      expect(
        reconcileDecision(
          error: false,
          serverSaysMissing: true,
          inOutbox: false,
          previousMisses: 2,
        ),
        ReconcileAction.markFailed,
      );
    });

    test('لسه في الطابور: مفيش حكم حتى لو السيرفر قال مش موجودة', () {
      expect(
        reconcileDecision(
          error: false,
          serverSaysMissing: true,
          inOutbox: true,
          previousMisses: 9,
        ),
        ReconcileAction.keepWaiting,
      );
    });
  });
}
