import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/background_delivery_reporter.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بلاغ التسليم من مسار الإشعار (التطبيق مقفول).
///
/// العيب: الـisolate الخلفي بيقوم من غير جلسة، و`_ensureClient` بترجّع null
/// لما مفيش جلسة (عن قصد: تجديد التوكن هناك بيلغي جلسة التطبيق). النتيجة
/// إن `mark_delivered` ما بيتبعتش خالص، والمرسل يفضل شايف ✓ واحدة حتى بعد
/// ما الإشعار يظهر على جهاز المستقبل.
///
/// الإصلاح: بنستخدم `access_token` المحفوظ على الجهاز على نداء REST واحد
/// — من غير SDK ومن غير تجديد.
///
/// flutter test test/background_delivery_token_test.dart
String _session({
  required String token,
  required Duration left,
}) {
  return jsonEncode(<String, Object?>{
    'access_token': token,
    'refresh_token': 'r',
    'expires_at': DateTime.now().add(left).millisecondsSinceEpoch ~/ 1000,
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    BackgroundDeliveryReporter.debugSend = null;
    BackgroundDeliveryReporter.debugPostRpc = null;
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  tearDown(() {
    BackgroundDeliveryReporter.debugPostRpc = null;
  });

  group('قراءة التوكن المحفوظ', () {
    test('توكن صالح بيتقرا', () {
      final String raw = _session(
        token: 'tok-1',
        left: const Duration(minutes: 30),
      );
      expect(
        BackgroundDeliveryReporter.accessTokenFromStored(raw),
        'tok-1',
      );
    });

    test('توكن منتهي ما بيتبعتش', () {
      final String raw = _session(
        token: 'tok-old',
        left: const Duration(minutes: -5),
      );
      expect(BackgroundDeliveryReporter.accessTokenFromStored(raw), isNull);
    });

    test('توكن بيموت بعد ٣٠ ثانية ما بيتبعتش (الطلب في الطريق)', () {
      final String raw = _session(
        token: 'tok-soon',
        left: const Duration(seconds: 30),
      );
      expect(BackgroundDeliveryReporter.accessTokenFromStored(raw), isNull);
    });

    test('مفيش جلسة أو نص مش مقروء: null مش استثناء', () {
      expect(BackgroundDeliveryReporter.accessTokenFromStored(null), isNull);
      expect(BackgroundDeliveryReporter.accessTokenFromStored(''), isNull);
      expect(BackgroundDeliveryReporter.accessTokenFromStored('{'), isNull);
      expect(BackgroundDeliveryReporter.accessTokenFromStored('{}'), isNull);
    });

    test('مفتاح التخزين هو نفسه اللي SDK بيحفظ بيه', () {
      // `sb-<project-ref>-auth-token` — لو اتغيّر، القراءة تفشل بصمت
      // والبلاغ يفضل مش بيتبعت.
      expect(
        BackgroundDeliveryReporter.sessionStorageKey,
        'sb-mgfjceiordojeptwtspy-auth-token',
      );
    });
  });

  group('البلاغ نفسه', () {
    test('مفيش جلسة في الـisolate بس فيه توكن محفوظ: البلاغ بيتبعت', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        BackgroundDeliveryReporter.sessionStorageKey: _session(
          token: 'tok-2',
          left: const Duration(minutes: 30),
        ),
      });
      final List<String> calls = <String>[];
      BackgroundDeliveryReporter.debugPostRpc =
          (String token, String chatId, int seq) async {
        calls.add('$token|$chatId|$seq');
        return 204;
      };

      final bool sent =
          await BackgroundDeliveryReporter.instance.report('chat-1', 7);

      expect(sent, isTrue);
      expect(calls, <String>['tok-2|chat-1|7']);
    });

    test('مفيش توكن: مفيش نداء، والنتيجة فشل', () async {
      var posted = 0;
      BackgroundDeliveryReporter.debugPostRpc =
          (String token, String chatId, int seq) async {
        posted++;
        return 204;
      };

      final bool sent =
          await BackgroundDeliveryReporter.instance.report('chat-1', 7);

      expect(sent, isFalse);
      expect(posted, 0);
    });

    test('السيرفر رفض (401): النتيجة فشل مش نجاح', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        BackgroundDeliveryReporter.sessionStorageKey: _session(
          token: 'tok-3',
          left: const Duration(minutes: 30),
        ),
      });
      BackgroundDeliveryReporter.debugPostRpc =
          (String token, String chatId, int seq) async => 401;

      expect(
        await BackgroundDeliveryReporter.instance.report('chat-1', 7),
        isFalse,
      );
    });

    test('seq ناقص: مفيش بلاغ برقم مش معروف', () async {
      var posted = 0;
      BackgroundDeliveryReporter.debugPostRpc =
          (String token, String chatId, int seq) async {
        posted++;
        return 204;
      };

      expect(await BackgroundDeliveryReporter.instance.report('chat-1', null),
          isFalse);
      expect(await BackgroundDeliveryReporter.instance.report('chat-1', 0),
          isFalse);
      expect(posted, 0);
    });
  });
}
