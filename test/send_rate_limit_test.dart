import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/send_rate_limit.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('hint بتاعة السيرفر فيها ٣ ثواني لإعادة المحاولة', () {
    final limit = SendRateLimit.from(const PostgrestException(
      message: 'rate limited',
      code: '53400',
      hint: 'retry_after_seconds=3',
    ));
    expect(limit, isNotNull);
    expect(limit!.retryAfter, const Duration(seconds: 3));
  });

  test('53400 مع retry_after_seconds في التفاصيل', () {
    final limit = SendRateLimit.from(PostgrestException(
      message: 'rate limited',
      code: '53400',
      details: <String, dynamic>{'retry_after_seconds': 12},
    ));
    expect(limit, isNotNull);
    expect(limit!.retryAfter, const Duration(seconds: 12));
    expect(limit.message, 'استنى ١٢ ثانية وجرّب تاني');
  });

  test('53400 من غير رقم واضح = 60 ثانية (نافذة الحد دقيقة)', () {
    final limit = SendRateLimit.from(PostgrestException(
      message: 'slow down',
      code: '53400',
    ));
    expect(limit!.retryAfter, const Duration(seconds: 60));
  });

  test('كود تاني مش حد سرعة', () {
    expect(
      SendRateLimit.from(PostgrestException(message: 'nope', code: '42501')),
      isNull,
    );
    expect(SendRateLimit.from(StateError('boom')), isNull);
  });

  test('الخطأ النصي بيتقرا كمان', () {
    final limit = SendRateLimit.from(
      Exception('{"code":"53400","retry_after_seconds":7}'),
    );
    expect(limit!.retryAfter, const Duration(seconds: 7));
  });

  test('تريجر الرسايل بيرفع P0001 من غير errcode - لازم يتقري كحد سرعة', () {
    // tg_rate_limit_message بيرفع استثناء PL/pgSQL عادي:
    //   raise exception 'rate limit: 30 رسالة في الدقيقة كحد أقصى';
    // من غير using errcode، فالكود اللي بيرجع P0001 والنص بس هو اللي بيقول
    // rate limit. قبل كده ده كان بيتعامل كفشل عام وطابور أوفلاين كبير بيضيع.
    final limit = SendRateLimit.from(PostgrestException(
      message: 'rate limit: 30 رسالة في الدقيقة كحد أقصى',
      code: 'P0001',
    ));
    expect(limit, isNotNull);
    expect(limit!.retryAfter, const Duration(seconds: 60));
  });

  test('P0001 من غير كلمة rate limit مش حد سرعة', () {
    expect(
      SendRateLimit.from(PostgrestException(
        message: 'chat not found',
        code: 'P0001',
      )),
      isNull,
    );
  });

  test('P0001 كنص خام كمان', () {
    final limit = SendRateLimit.from(
      Exception('PostgrestException(message: rate limit hit, code: P0001)'),
    );
    expect(limit, isNotNull);
  });
}
