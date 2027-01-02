// test-quality: يصنّف رفض RLS (42501/403) كرفض دائم مقابل مؤقت — منطق تصنيف أخطاء، مفيش واجهة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/message_send_rejection.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// الرفض الدائم: 42501/403 قرار صلاحيات، مش عطل شبكة.
///
/// التصنيف ده هو اللي بيقرر إذا كان فيه «حاول تاني» ولا لأ، فأي كود بيتحول
/// لرفض دائم بالغلط معناه رسالة سليمة بتتقفل من غير ما المستخدم يعرف
/// السبب. والعكس: رفض دائم بيتعامل كعابر = زرار مستحيل ينجح.
void main() {
  group('رفض دائم', () {
    test('42501 من RLS (مش عضو/مش مسموح) رفض دائم بسبب مفهوم', () {
      final rejection = PermanentSendRejection.from(const PostgrestException(
        message: 'new row violates row-level security policy for table "messages"',
        code: '42501',
      ));
      expect(rejection, isNotNull);
      expect(rejection!.reason, PermanentSendRejection.notAllowedText);
    });

    test('403 رفض دائم', () {
      final rejection = PermanentSendRejection.from(
        const PostgrestException(message: 'Forbidden', code: '403'),
      );
      expect(rejection, isNotNull);
      expect(rejection!.reason, PermanentSendRejection.notAllowedText);
    });

    test('42501 مع نص الحظر: السبب هو نص السيرفر (محظور)', () {
      final rejection = PermanentSendRejection.from(const PostgrestException(
        message: PermanentSendRejection.blockedText,
        code: '42501',
      ));
      expect(rejection, isNotNull);
      expect(rejection!.reason, PermanentSendRejection.blockedText);
      expect(rejection.reason, contains('مش مسموح'));
    });
  });

  group('حالات مؤقتة — سلوكها مايتغيّرش', () {
    test('5xx / خطأ داخلي في السيرفر مش رفض دائم', () {
      expect(
        PermanentSendRejection.from(
          const PostgrestException(message: 'internal error', code: 'XX000'),
        ),
        isNull,
      );
      expect(
        PermanentSendRejection.from(
          const PostgrestException(message: 'boom', code: '500'),
        ),
        isNull,
      );
    });

    test('انقطاع الشبكة / المهلة / deadlock مش رفض دائم', () {
      for (final error in <Object>[
        const PostgrestException(message: 'timeout', code: '57014'),
        const PostgrestException(message: 'deadlock', code: '40P01'),
        Exception('ClientException: Failed to fetch'),
        Exception('SocketException: no route to host'),
        StateError('الصلاحية اتلغت'),
      ]) {
        expect(PermanentSendRejection.from(error), isNull, reason: '$error');
      }
    });

    test('توكن منتهي (401/PGRST301) مش رفض دائم', () {
      expect(
        PermanentSendRejection.from(
          const PostgrestException(message: 'JWT expired', code: 'PGRST301'),
        ),
        isNull,
      );
    });
  });
}
