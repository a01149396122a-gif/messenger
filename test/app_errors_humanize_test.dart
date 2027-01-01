import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_errors.dart';

/// تصنيف الأخطاء كان بالمطابقة الجزئية: `'session'` و`'policy'` و`'401'`
/// و`'404'` كـsubstring. فأي رسالة فيها `session_id` كانت بتطلع «الجلسة
/// انتهت»، وأي معرّف فيه `401` كان بياخد نفس الرسالة.
///
/// الاختبار ده بيقفل الاتجاهين: الحالات الحقيقية بتتصنّف صح، والنصوص اللي
/// فيها الكلمة بالغلط مابتصنّفش.
void main() {
  const String session = 'الجلسة انتهت — سجّل الدخول تاني';
  const String forbidden = 'مالكش صلاحية للخطوة دي';
  const String missing = 'الحاجة دي مش موجودة — يمكن اتمسحت';
  const String generic = 'حصلت مشكلة — جرّب تاني';

  setUp(() => AppErrors.delegate = null);
  tearDown(() => AppErrors.delegate = null);

  group('أخطاء حقيقية بتتصنّف زي ما هي', () {
    test('JWT منتهي', () {
      expect(AppErrors.humanize(Exception('JWT expired')), session);
    });

    test('استثناء جلسة مفقودة من Supabase', () {
      expect(
        AppErrors.humanize(Exception('AuthSessionMissingException()')),
        session,
      );
    });

    test('كود 401 كتوكن لوحده', () {
      expect(
        AppErrors.humanize(Exception('PostgrestException(message: x, code: 401)')),
        session,
      );
    });

    test('row-level security policy', () {
      expect(
        AppErrors.humanize(
          Exception('new row violates row-level security policy for table'),
        ),
        forbidden,
      );
    });

    test('كود 404 كتوكن لوحده', () {
      expect(
        AppErrors.humanize(Exception('PostgrestException(code: 404)')),
        missing,
      );
    });
  });

  group('كلمة بتشبه الخطأ مابتصنّفش', () {
    test('session_id مش جلسة منتهية', () {
      expect(
        AppErrors.humanize(Exception('rpc failed: session_id=9f2c not supplied')),
        generic,
      );
    });

    test('معرّف فيه 401 مش كود', () {
      expect(AppErrors.humanize(Exception('chat_2401 مالقاش صف')), generic);
    });

    test('uuid فيه 4010 مش كود', () {
      expect(
        AppErrors.humanize(
          Exception('id 550e8400-e29b-4010-a716-446655440000'),
        ),
        generic,
      );
    });

    test('privacy_policy مش صلاحية', () {
      expect(
        AppErrors.humanize(Exception('privacy_policy_required')),
        generic,
      );
    });
  });

  test('المترجم اللي التطبيق بيركّبه بيفضل الأول', () {
    AppErrors.delegate = (Object error) => 'رسالة مخصصة';
    expect(AppErrors.humanize(Exception('JWT expired')), 'رسالة مخصصة');
  });
}
