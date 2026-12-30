import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/background_delivery_reporter.dart';

/// مسار الجلسة في الـisolate الخلفي — المكان اللي كان ممكن يخلّي إصلاح
/// التيك يبان شغال وهو مش شغال.
///
/// `Supabase.initialize` جوه isolate الإشعارات بيعتمد على تخزين محلي
/// وبلَجِنز، والـisolate بيقوم من غيرهم. فلو الجلسة ما رجعتش،
/// `_rpcMarkDelivered` بيرمي `no_session` والبلاغ ما بيتبعتش — والتيك يفضل
/// ✓ واحدة زي قبل الإصلاح بالظبط. التستات القديمة كلها `debugSend` mock،
/// يعني كانت بتختبر التوصيلات مش الجلسة.
void main() {
  group('refreshTokenFromStored', () {
    test('بيقرا التوكن من شكل supabase_flutter المحفوظ', () {
      final String stored = jsonEncode(<String, Object?>{
        'currentSession': <String, Object?>{
          'access_token': 'a',
          'refresh_token': 'r-123',
          'expires_at': 1,
        },
        'expiresAt': 1,
      });
      expect(
        BackgroundDeliveryReporter.refreshTokenFromStored(stored),
        'r-123',
      );
    });

    test('مفيش جلسة محفوظة → null', () {
      expect(
        BackgroundDeliveryReporter.refreshTokenFromStored(
          jsonEncode(<String, Object?>{'currentSession': null}),
        ),
        isNull,
      );
    });

    test('توكن فاضي أو مش نص → null', () {
      expect(
        BackgroundDeliveryReporter.refreshTokenFromStored(
          jsonEncode(<String, Object?>{
            'currentSession': <String, Object?>{'refresh_token': ''},
          }),
        ),
        isNull,
      );
      expect(
        BackgroundDeliveryReporter.refreshTokenFromStored(
          jsonEncode(<String, Object?>{
            'currentSession': <String, Object?>{'refresh_token': 42},
          }),
        ),
        isNull,
      );
    });

    test('JSON تالف أو null → null من غير ما يرمي', () {
      expect(BackgroundDeliveryReporter.refreshTokenFromStored('{مش JSON'), isNull);
      expect(BackgroundDeliveryReporter.refreshTokenFromStored(''), isNull);
      expect(BackgroundDeliveryReporter.refreshTokenFromStored(null), isNull);
    });
  });

  test('بلاغ بحمولة من غير seq ما بيتبعتش', () async {
    int calls = 0;
    BackgroundDeliveryReporter.debugSend = (String chatId, int seq) async {
      calls++;
      return null;
    };
    addTearDown(() => BackgroundDeliveryReporter.debugSend = null);

    final BackgroundDeliveryReporter reporter = BackgroundDeliveryReporter();
    expect(await reporter.report('chat-1', null), isFalse);
    expect(await reporter.report('chat-1', 0), isFalse);
    expect(calls, 0, reason: 'مفيش نداء من غير seq');
  });
}
