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
    SupabaseConnectionWarmup.resetForTesting();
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

  test('أول تركيز على الكومبوزر يعيد تسخين نفس العميل مرة واحدة', () async {
    final List<String> paths = <String>[];
    final http.Client mock = MockClient((http.Request request) async {
      paths.add(request.url.path);
      return http.Response('{"version":"test"}', 200);
    });
    // نمرر mock client نفسه اللي يمثل عميل Supabase المشترك.
    SupabaseConnectionWarmup.configure(
      client: mock,
      baseUrl: 'https://demo.supabase.co',
    );

    await SupabaseConnectionWarmup.warmAtBoot();
    await SupabaseConnectionWarmup.onFirstComposerFocus();
    await SupabaseConnectionWarmup.onFirstComposerFocus();

    expect(
        paths,
        <String>[
          '/auth/v1/health',
          '/auth/v1/health',
        ],
        reason: 'الإقلاع مرة، وأول تركيز مرة، والتركيز التالي لا يكرر الطلب');
    mock.close();
  });

  test('فتح الشات والرجوع للمقدمة يعيدان تحضير الاتصال المشترك', () async {
    final List<String> paths = <String>[];
    final http.Client mock = MockClient((http.Request request) async {
      paths.add(request.url.path);
      return http.Response('{"version":"test"}', 200);
    });
    SupabaseConnectionWarmup.configure(
      client: mock,
      baseUrl: 'https://demo.supabase.co',
    );

    await SupabaseConnectionWarmup.onChatOpenedOrResumed();
    await SupabaseConnectionWarmup.onChatOpenedOrResumed();

    expect(paths, <String>['/auth/v1/health', '/auth/v1/health']);
    mock.close();
  });

  test('المحادثة تسخّن عند الفتح والرجوع من الخلفية', () {
    final String source =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    final int init = source.indexOf('void initState()');
    final int resume = source.indexOf('void didChangeAppLifecycleState(');
    expect(init, greaterThan(0));
    expect(resume, greaterThan(init));
    expect(
      source.indexOf('SupabaseConnectionWarmup.onChatOpenedOrResumed()', init),
      greaterThan(init),
    );
    expect(
      source.indexOf('SupabaseConnectionWarmup.onChatOpenedOrResumed()', resume),
      greaterThan(resume),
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

  test('المحادثة بتسخّن الاتصال عند أول تركيز على الكومبوزر', () {
    final String source =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    final int focus = source.indexOf('void _onComposerFocusChanged()');
    final int warm = source.indexOf(
      'SupabaseConnectionWarmup.onFirstComposerFocus()',
      focus,
    );
    final int close = source.indexOf('\n  }', focus);
    expect(focus, greaterThan(0));
    expect(warm, greaterThan(focus));
    expect(close, greaterThan(warm));
  });

  test('الإقلاع بيبدأ التحضير قبل Supabase.initialize على العميل المشترك', () {
    final String source = File('lib/main.dart').readAsStringSync();
    final int warm = source.indexOf('SupabaseConnectionWarmup.warmAtBoot()');
    final int configure = source.indexOf('SupabaseConnectionWarmup.configure(');
    final int init = source.indexOf('await Supabase.initialize(');
    expect(configure, greaterThan(0));
    expect(warm, greaterThan(configure));
    expect(warm, lessThan(init));
    expect(
      RegExp(r'client:\s*supabaseClient').hasMatch(source),
      isTrue,
      reason: 'الإقلاع والتركيز لازم يستخدموا عميل Supabase نفسه',
    );
  });
}
