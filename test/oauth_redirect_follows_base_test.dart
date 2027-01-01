import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/config/oauth.dart';

/// redirect جوجل مايبقاش مثبّت على نسخة الإنتاج.
///
/// قبل الإصلاح: `kGoogleWebRedirectUrl = kWebAppUrl` — الدخول من `/staging/`
/// كان بيرجع لنسخة الإنتاج والجلسة تضيع.
///
/// flutter test test/oauth_redirect_follows_base_test.dart
void main() {
  test('عنوان الرجوع مش مثبّت على الإنتاج', () {
    expect(googleWebRedirectUrl, isNot(kWebAppUrl),
        reason: 'الرجوع لازم يتبع Uri.base اللي التطبيق شغال عليه');
  });

  test('العنوان بيخلص بسلاش وبدون query أو fragment', () {
    final Uri uri = Uri.parse(googleWebRedirectUrl);
    expect(uri.query, isEmpty);
    expect(uri.fragment, isEmpty);
    expect(uri.path.endsWith('/'), isTrue,
        reason: 'Supabase بيطابق الـredirect بالحرف');
  });
}
