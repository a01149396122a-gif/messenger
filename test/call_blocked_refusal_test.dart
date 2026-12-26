import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// رفض المكالمة بسبب الحظر: السيرفر بيرمي errcode 42501 بنص عربي واضح
/// (`مش مسموح تعمل مكالمة مع المستخدم ده`). لازم المستخدم يشوف النص ده،
/// وممنوع يتقري كعطل شبكة («مش قادر أبدأ المكالمة — جرّب تاني»).
void main() {
  PostgrestException serverRaised(String message, {String code = '42501'}) {
    return PostgrestException(message: message, code: code);
  }

  group('رفض المكالمة بسبب الحظر', () {
    test('بيتعرف من نص السيرفر نفسه', () {
      expect(
        CallService.isBlockedCallError(
          serverRaised(CallService.blockedCallText),
        ),
        isTrue,
      );
    });

    test('بيتعرف حتى لو الخطأ مش PostgrestException', () {
      // نفس النص ممكن يوصل من مسار تاني (بث، إعادة محاولة) من غير النوع.
      expect(
        CallService.isBlockedCallError(
          StateError('bad request: ${CallService.blockedCallText}'),
        ),
        isTrue,
      );
    });

    test('42501 من RLS مش حظر: النص هو اللي بيفرق', () {
      expect(
        CallService.isBlockedCallError(
          serverRaised('new row violates row-level security policy'),
        ),
        isFalse,
      );
    });

    test('المستخدم بيشوف نص السيرفر مش رسالة عامة', () {
      final message = CallService.startErrorMessage(
        serverRaised(CallService.blockedCallText),
      );
      expect(message, CallService.blockedCallText);
      expect(message, isNot(contains('جرّب تاني')));
      expect(message.toLowerCase(), isNot(contains('اتصال')));
    });

    test('فشل الشبكة لسه بيقول «جرّب تاني»', () {
      // الحارس اللي على الناحية التانية: التغيير مابلعش أخطاء الشبكة.
      final message = CallService.startErrorMessage(
        Exception('SocketException: failed host lookup'),
      );
      expect(message, contains('جرّب تاني'));
    });
  });
}
