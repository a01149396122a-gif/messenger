// تحضير اتصال Supabase قبل النداءات المهمة.
//
// القياس على الجهاز: `boot_snapshot()` بتاخد ٣١ms على السيرفر و~٦٢٠ms عند
// العميل — الوقت كله في تحضير الاتصال (DNS/TLS/HTTP) مش في الاستعلام.
// التحضير بيتبعت بعد `Supabase.initialize` مباشرة، فالتكلفة دي بتتوازى مع
// قراءة الإعدادات المحلية بدل ما تتحمّل في وش أول نداء حقيقي.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:messenger/data/timed_http_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    TimedHttpClient.debugFirstCallPath = null;
    TimedHttpClient.debugFirstCallMs = null;
  });

  test('التحضير بيبعت طلب واحد على /auth/v1/health', () async {
    final List<String> paths = <String>[];
    final TimedHttpClient client = TimedHttpClient(MockClient((
      http.Request request,
    ) async {
      paths.add(request.url.path);
      return http.Response('{"version":"test"}', 200);
    }));

    await warmUpSupabaseConnection(
      client,
      baseUrl: 'https://demo.supabase.co',
    );

    expect(
      paths,
      <String>['/auth/v1/health'],
      reason: 'التحضير لازم يبعت طلب واحد بس، وعلى أرخض مسار متاح',
    );
  });

  test('رد فاشل من التحضير ما بيرميش', () async {
    final TimedHttpClient client = TimedHttpClient(MockClient((
      http.Request request,
    ) async {
      return http.Response('unavailable', 503);
    }));

    // لو رمى، التست بيفشل من غير expect — وده المطلوب: التحضير مش شرط إقلاع.
    await warmUpSupabaseConnection(
      client,
      baseUrl: 'https://demo.supabase.co',
    );
  });

  test('أول نداء بيتسجل مرة واحدة، واللي بعده مابيغيّرش الرقم', () async {
    final TimedHttpClient client = TimedHttpClient(MockClient((
      http.Request request,
    ) async {
      return http.Response('{}', 200);
    }));

    await client.get(Uri.parse('https://demo.supabase.co/rest/v1/first'));
    final String? firstPath = TimedHttpClient.debugFirstCallPath;
    final int? firstMs = TimedHttpClient.debugFirstCallMs;

    await client.get(Uri.parse('https://demo.supabase.co/rest/v1/second'));

    expect(firstPath, '/rest/v1/first');
    expect(firstMs, isNotNull);
    expect(
      TimedHttpClient.debugFirstCallPath,
      '/rest/v1/first',
      reason: 'الرقم بيتسجل لأول نداء بس — لو اتغيّر، القياس بيبقى لآخر '
          'نداء مش لأول اتصال بارد',
    );
  });

  test('main بيبدأ التحضير قبل Supabase.initialize وعلى نفس العميل', () {
    final String source = File('lib/main.dart').readAsStringSync();
    final int warm = source.indexOf('warmUpSupabaseConnection(');
    final int init = source.indexOf('await Supabase.initialize(');
    expect(warm, greaterThan(0), reason: 'التحضير اتشال من الإقلاع');
    expect(init, greaterThan(0));
    expect(
      warm,
      lessThan(init),
      reason: 'التحضير لازم يبدأ قبل initialize — وإلا `recoverSession` بيسبق على السوكت البارد',
    );
    expect(
      RegExp(r'warmUpSupabaseConnection\(\s*supabaseClient,').hasMatch(source),
      isTrue,
      reason: 'التحضير لازم يمشي على نفس عميل Supabase، مش عميل تاني ببركة اتصالات تانية',
    );
  });
}
