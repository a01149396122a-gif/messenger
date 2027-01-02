// test-quality: يصنّف أكواد الخطأ (42501/401) في مسار إعادة المحاولة وقت الإقلاع — منطق حالة بحت، مفيش واجهة.
// `boot_snapshot` على القاعدة مش `security definer` وبتنادي
// `my_account_state()` (authenticated بس). نداء بدور anon بيرمي 42501
// والإقلاع كله بيضيع. التمييز بين «لسه مش جاهز» و«عطل حقيقي» هو اللي
// بيحدد إذا كان النداء يتكرر ولا يظهر خطأ.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/account_state.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  PostgrestException err(String code) =>
      PostgrestException(message: 'permission denied', code: code);

  test('42501 = لسه مش جاهز (anon قبل تحميل التوكن)', () {
    expect(isAuthNotReadyError(err('42501')), isTrue);
  });

  test('401 = لسه مش جاهز', () {
    expect(isAuthNotReadyError(err('401')), isTrue);
  });

  test('أخطاء تانية مش «لسه مش جاهز»', () {
    expect(isAuthNotReadyError(err('P0001')), isFalse);
    expect(isAuthNotReadyError(err('23505')), isFalse);
    expect(isAuthNotReadyError(Exception('SocketException')), isFalse);
  });

  test('خطأ مش Postgrest مش «لسه مش جاهز» حتى لو نصه فيه 42501', () {
    expect(isAuthNotReadyError(StateError('42501')), isFalse);
  });
}
