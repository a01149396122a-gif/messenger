import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:messenger/data/app_config_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// السبب الجذري للـ401 المتكرر في كل تشغيل:
///
/// `app_config` عليها `revoke all from anon` و`grant select to authenticated`
/// (`supabase/patch_003_features.sql:121-124`)، و`my_account_state` نفس
/// الحاجة (`patch_141_admin_console.sql:129-130`). لكن `AppConfigService.load()`
/// و`AccountStateGate` كانوا بيبعتوا الطلب **قبل** ما الجلسة تترجع، فالطلب
/// بيطلع بمفتاح anon → 42501 permission denied → الكود بيبلعها ويرجّع null.
///
/// النتيجة: صف `app_config` ما بيتقراش خالص، والحالة تفضل `active` للأبد.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppConfigService service(
    List<String> calls, {
    required bool hasSession,
  }) {
    // الـfeed بقى بيتقرا من اللينك الحقيقي (`_fetchText`)، مش من `feedLoader`
    // (اللي بقى للـoverride بس). فبنرد على اللينك ده بالـJSON وبنسجّل
    // الطلبات كلها — عشان نقدر نتأكد إن `app_config` نفسه مابيتطلبش من غير
    // جلسة، والـfeed بيكمّل لوحده.
    final http.Client mock = MockClient((http.Request req) async {
      calls.add(req.url.toString());
      if (req.url.toString() == AppConfig.releaseFeedUrl) {
        return http.Response(
          '{"latest_build": 351, "latest_version": "0.3.351+351", '
          '"download_url": "https://example.com/a.apk"}',
          200,
        );
      }
      return http.Response('null', 200);
    });
    return AppConfigService(
      client: SupabaseClient('https://demo.supabase.co', 'anon-key',
          httpClient: mock),
      httpClient: mock,
      hasSession: () => hasSession,
      feedLoader: () async =>
          '{"latest_build": 351, "latest_version": "0.3.351+351", '
          '"download_url": "https://example.com/a.apk"}',
    );
  }

  test('من غير جلسة: مفيش طلب على app_config والـfeed بيكمّل', () async {
    final calls = <String>[];
    final config = await service(calls, hasSession: false).load();

    expect(
      calls.where((String u) => u.contains('app_config')),
      isEmpty,
      reason: 'الطلب اتبعت من غير جلسة — ده اللي بيرجع 42501 ويتبلع',
    );
    expect(config?.latestBuild, 351, reason: 'الـfeed لازم يفضل شغال لوحده');
  });

  test('مع جلسة: الطلب بيطلع فعلًا على app_config', () async {
    final calls = <String>[];
    await service(calls, hasSession: true).load();

    expect(
      calls.where((String u) => u.contains('app_config')),
      isNotEmpty,
      reason: 'بجلسة موجودة لازم نقرا الصف — ده اللي بيوصّل إعدادات النسخة',
    );
  });
}
