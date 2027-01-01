// عطل: ١٦٧ نداء شبكة، ٨ بس عليهم مهلة. أي اتصال «بيعلّق» (السيرفر مش
// بيرد والسوكت مفتوح) كان بيسيب الشاشة على سبينر للأبد: تسجيل الدخول،
// تغيير الاسم، حذف مجموعة، تسليم الملكية، البحث.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:messenger/data/request_timeout.dart';
import 'package:messenger/data/timed_http_client.dart';

Future<http.Response> _never() => Completer<http.Response>().future;

void main() {
  test('مهل مختلفة لكل نوع: عادي ٢٠ث · دالة ٦٠ث · نقل ملفات ٥ دقايق', () {
    expect(RequestTimeouts.forPath('/rest/v1/chats'), RequestTimeouts.standard);
    expect(RequestTimeouts.forPath('/auth/v1/token'),
        RequestTimeouts.standard);
    expect(RequestTimeouts.forPath('/functions/v1/media-verify'),
        RequestTimeouts.function);
    expect(RequestTimeouts.forPath('/storage/v1/object/chat/a.png'),
        RequestTimeouts.transfer);
    // النقل أطول من العادي بكتير: رقم واحد للكل كان هيقطع الرفع.
    expect(RequestTimeouts.transfer, greaterThan(RequestTimeouts.standard));
  });

  test('نداء بينجح: بيعدّي زي ما هو من غير أي تغيير', () async {
    final client = TimedHttpClient(
      MockClient((_) async => http.Response('ok', 200)),
    );
    final response = await client.get(Uri.parse('https://x.test/rest/v1/chats'));
    expect(response.statusCode, 200);
    expect(response.body, 'ok');
  });

  test('نداء بيعلّق: بيقطع بـRequestTimeout مش للأبد', () async {
    final client = TimedHttpClient(
      MockClient((_) => _never()),
      timeouts: (String path) => const Duration(milliseconds: 30),
    );
    await expectLater(
      client.get(Uri.parse('https://x.test/rest/v1/chats')),
      throwsA(isA<RequestTimeout>()),
    );
  });

  test('الرفع الكبير معلّق: مابيتقطعش بمهلة النداء العادي', () async {
    // نفس النداء المعلّق، بس مسار نقل ملفات: المهلة بتاعته ٥ دقايق،
    // فبعد ٢٠ ثانية (مهلة النداء العادي) لازم يكون لسه شغال.
    var settled = false;
    final client = TimedHttpClient(
      MockClient((_) => _never()),
      timeouts: (String path) => path.contains('/storage/v1/object')
          ? const Duration(minutes: 5)
          : const Duration(milliseconds: 30),
    );
    unawaited(client
        .put(Uri.parse('https://x.test/storage/v1/object/chat/v.mp4'))
        .then((_) => settled = true, onError: (_) => settled = true));
    await Future<void>.delayed(const Duration(milliseconds: 150));
    expect(settled, isFalse, reason: 'الرفع لازم يفضل شغال');
  });

  test('نداء بيرمي خطأ فورًا: الخطأ بيوصل زي ما هو', () async {
    final client = TimedHttpClient(MockClient(
      (_) async => throw const SocketException('boom'),
    ));
    await expectLater(
      client.get(Uri.parse('https://x.test/rest/v1/chats')),
      throwsA(isA<SocketException>()),
    );
  });

  test('الرفع الكبير مايتقطعش بمهلة النداء العادي', () {
    final transfer = RequestTimeouts.forPath('/storage/v1/object/chat/v.mp4');
    final standard = RequestTimeouts.forPath('/rest/v1/messages');
    expect(transfer.inMinutes, 5);
    expect(standard.inSeconds, 20);
  });

  test('رسالة المستخدم مفهومة وبالعربي', () {
    expect(RequestTimeout.message, contains('الشبكة بطيئة'));
    expect(RequestTimeout.message, contains('جرّب تاني'));
  });

  test('main بيتمرر الغلاف لـSupabase (مكان واحد)', () {
    final source = File('lib/main.dart').readAsStringSync();
    // الغلاف بيتبني **مرة واحدة** وبيتشارك بين تحضير الاتصال و`Supabase.initialize`:
    // عميل تاني معناه بركة اتصالات تانية، والتحضير يدفع تكلفة الاتصال مرتين.
    expect(
      RegExp(r'createSupabaseHttpClient\(\)').allMatches(source).length,
      1,
      reason: 'الغلاف لازم يتعمل مرة واحدة بس — لا عميل خام ولا عميل تاني للتحضير',
    );
    expect(
      RegExp(r'final http\.Client supabaseClient = createSupabaseHttpClient\(\);')
          .hasMatch(source),
      isTrue,
      reason: 'العميل لازم يتخزن في متغير واحد يتشارك بين التحضير والتهيئة',
    );
    expect(source.contains('httpClient: supabaseClient,'), isTrue,
        reason: 'المهلة العامة اتشالت من Supabase.initialize');
  });
}
