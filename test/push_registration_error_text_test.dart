// test-quality: يثبّت خريطة نص فشل تسجيل الإشعارات (خطأ المنصة ← صياغة عربية) — قيم راجعة من دالة ثابتة، مفيش فعل واجهة ولا حدث.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/push_service.dart';

/// نص فشل تسجيل الإشعارات في الإعدادات.
///
/// قبل كده الشاشة كانت بتعرض سبب الفشل الخام زي ما جه من المنصة
/// (`start: [firebase_messaging/permission-blocked] Messaging: ...`) لمستخدم
/// عربي. دلوقتي الخام بيتسجل في اللوج، والشاشة بتعرض صياغة عربية حسب الحالة.
/// التست ده بيثبّت كل حالة على حدة، عشان أي تغيير في الصياغة أو الترتيب
/// يتلقط.
///
/// بيتشغل بـ: flutter test test/push_registration_error_text_test.dart
void main() {
  group('registrationErrorText', () {
    test('إذن الإشعارات مقفول على الجهاز → نص الإعدادات', () {
      expect(
        PushService.registrationErrorText(
          'start: [firebase_messaging/permission-blocked] Messaging: '
          'Notifications are not allowed',
        ),
        'الإشعارات مش مفعّلة على الجهاز ده — فعّلها من إعدادات الجهاز.',
      );
    });

    test('رفض إذن بكلمة denied كمان بيتقرا إذن مش مفعّل', () {
      expect(
        PushService.registrationErrorText('permission denied by user'),
        'الإشعارات مش مفعّلة على الجهاز ده — فعّلها من إعدادات الجهاز.',
      );
    });

    test('فشل حفظ التوكن على السيرفر → نص مختلف عن الإذن', () {
      expect(
        PushService.registrationErrorText(
          'register_device_token failed: 42501 permission denied',
        ),
        'مش قادر أحفظ تسجيل الإشعارات — جرّب تاني.',
      );
    });

    test('سبب عربي لحفظ التوكن بيتقرا زي الإنجليزي', () {
      expect(
        PushService.registrationErrorText('فشل حفظ التوكن'),
        'مش قادر أحفظ تسجيل الإشعارات — جرّب تاني.',
      );
    });

    test('أي سبب تاني → النص العام', () {
      expect(
        PushService.registrationErrorText('socket closed unexpectedly'),
        'مش قادر أسجّل الإشعارات — جرّب تاني.',
      );
    });

    // النص اللي بيظهر للمستخدم لازم يكون عربي ومفهوم، ومش استثناء خام.
    test('مفيش نص خام إنجليزي بيطلع للمستخدم في أي حالة', () {
      const List<String> raw = <String>[
        'start: [firebase_messaging/permission-blocked] Messaging: '
            'Notifications are not allowed',
        'register_device_token failed: 42501 permission denied',
        'socket closed unexpectedly',
      ];
      for (final String reason in raw) {
        final String shown = PushService.registrationErrorText(reason);
        expect(shown, isNot(contains('firebase_messaging')));
        expect(shown, isNot(contains('Messaging:')));
        expect(shown, isNot(contains('failed')));
        expect(shown, isNot(contains('permission')));
        expect(shown, isNot(contains('socket')));
        // لازم ينتهي بجملة تفهّم المستخدم يعمل إيه.
        expect(
          shown.contains('جرّب تاني') || shown.contains('إعدادات الجهاز'),
          isTrue,
          reason: 'النص «$shown» مش بيقول للمستخدم يعمل إيه',
        );
      }
    });
  });
}
