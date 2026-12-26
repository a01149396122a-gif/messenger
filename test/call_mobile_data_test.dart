import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_diagnostics.dart';
import 'package:messenger/features/calls/call_network.dart';

void main() {
  group('نوع الشبكة', () {
    test('بيانات موبايل من أسماء واجهات أندرويد', () {
      expect(
        networkKindFromNames(<String>['rmnet_data0', 'dummy0']),
        CallNetworkKind.cellular,
      );
      expect(
        networkKindFromNames(<String>['ccmni0']),
        CallNetworkKind.cellular,
      );
    });

    test('واي فاي', () {
      expect(networkKindFromNames(<String>['wlan0']), CallNetworkKind.wifi);
      expect(networkKindFromNames(<String>['ap0']), CallNetworkKind.wifi);
    });

    test('الواي فاي بيغلب بيانات الموبايل لو الاتنين موجودين', () {
      // أندرويد بيسيب `rmnet_data0` شغالة والواي فاي متوصل. القاعدة القديمة
      // (أول rmnet = بيانات) كانت بتحوّل معظم الأجهزة لبيانات موبايل،
      // فالمكالمة تتبني relay إجباري وكل الترافيك يعدّي على TURN.
      expect(
        networkKindFromNames(<String>['wlan0', 'rmnet_data1']),
        CallNetworkKind.wifi,
      );
      expect(
        networkKindFromNames(<String>['rmnet_data1', 'wlan0']),
        CallNetworkKind.wifi,
      );
    });

    test('مفيش واجهات معروفة = unknown', () {
      expect(networkKindFromNames(<String>['lo', 'xyz']), CallNetworkKind.unknown);
    });
  });

  group('إعدادات ICE', () {
    test('بيانات موبايل + سيرفر وسيط: relay إجباري', () {
      final policy = CallIcePolicy.forNetwork(
        CallNetworkKind.cellular,
        hasTurnServers: true,
      );
      expect(policy.relayOnly, isTrue);
    });

    test('بيانات موبايل من غير سيرفر وسيط: بنجرب المباشر', () {
      // الكوتة خلصت و`ice-servers` رجّع STUN بس. relay إجباري بقائمة سيرفرات
      // فاضية = كل مكالمة بتفشل بعد ~١٣ ثانية، والمباشر كان ممكن ينجح.
      final policy = CallIcePolicy.forNetwork(
        CallNetworkKind.cellular,
        hasTurnServers: false,
      );
      expect(policy.relayOnly, isFalse);
    });

    test('على الواي فاي والشبكة المجهولة: بنجرب المباشر الأول', () {
      expect(
        CallIcePolicy.forNetwork(
          CallNetworkKind.wifi,
          hasTurnServers: true,
        ).relayOnly,
        isFalse,
      );
      expect(
        CallIcePolicy.forNetwork(
          CallNetworkKind.unknown,
          hasTurnServers: true,
        ).relayOnly,
        isFalse,
      );
    });
  });

  group('إعادة محاولة ICE', () {
    test('محاولة واحدة بس والمكالمة لسه مفتوحة', () {
      expect(
        shouldRetryIce(attempts: 0, maxAttempts: 1, callStillOpen: true),
        isTrue,
      );
      expect(
        shouldRetryIce(attempts: 1, maxAttempts: 1, callStillOpen: true),
        isFalse,
      );
    });

    test('مفيش إعادة محاولة لو المكالمة اتقفلت', () {
      expect(
        shouldRetryIce(attempts: 0, maxAttempts: 3, callStillOpen: false),
        isFalse,
      );
    });
  });

  group('تشخيص المكالمة', () {
    test('بيحسب وقت الاتصال والرنين من الأوقات', () {
      final start = DateTime(2026, 12, 21, 12, 0, 0);
      final diag = CallDiagnostics(
        startedAt: start,
        offerSentAt: start.add(const Duration(milliseconds: 400)),
        answerReceivedAt: start.add(const Duration(seconds: 3)),
        iceConnectedAt: start.add(const Duration(seconds: 5)),
      );
      expect(diag.ringMs, 3000);
      expect(diag.signalMs, 2600);
      expect(diag.connectMs, 5000);
    });

    test('بيعرف إن المكالمة عدّت على السيرفر الوسيط', () {
      expect(
        const CallDiagnostics(candidatePairType: 'relay').usedRelay,
        isTrue,
      );
      expect(
        const CallDiagnostics(candidatePairType: 'host').usedRelay,
        isFalse,
      );
    });

    test('التحويل لـJSON والرجوع منه بيحافظ على الأرقام', () {
      final diag = CallDiagnostics(
        callId: 'c1',
        networkKind: CallNetworkKind.cellular,
        relayOnly: true,
        startedAt: DateTime(2026, 12, 21, 12, 0, 0),
        iceConnectedAt: DateTime(2026, 12, 21, 12, 0, 4),
        candidatePairType: 'relay',
        rttMs: 180,
        jitterMs: 12,
        lossPercent: 1.5,
        iceRetries: 1,
        endReason: 'hangup',
      );
      final back = CallDiagnostics.fromJson(diag.toJson());
      expect(back.networkKind, CallNetworkKind.cellular);
      expect(back.relayOnly, isTrue);
      expect(back.candidatePairType, 'relay');
      expect(back.rttMs, 180);
      expect(back.iceRetries, 1);
      expect(back.connectMs, 4000);
      expect(back.usedRelay, isTrue);
    });

    test('السطور المعروضة بتقول المسار والوقت', () {
      final diag = CallDiagnostics(
        networkKind: CallNetworkKind.cellular,
        relayOnly: true,
        startedAt: DateTime(2026, 12, 21, 12, 0, 0),
        answerReceivedAt: DateTime(2026, 12, 21, 12, 0, 2),
        candidatePairType: 'relay',
      );
      final text = diag.linesAr.join('\n');
      expect(text, contains('بيانات موبايل'));
      expect(text, contains('relay'));
      expect(text, contains('٢.٠'));
    });
  });

  group('تلميح سبب الفشل', () {
    CallDiagnostics failedWith({
      int turnServers = 4,
      int iceHttpStatus = 0,
      String iceError = '',
      int localRelay = 1,
      int remote = 2,
      DateTime? answer,
    }) {
      return CallDiagnostics(
        endReason: 'ice_failed',
        turnServers: turnServers,
        iceHttpStatus: iceHttpStatus,
        iceError: iceError,
        localRelayCandidates: localRelay,
        remoteCandidates: remote,
        answerReceivedAt: answer,
      );
    }

    test('مفيش سيرفر وسيط: بيقول كود نداء ice-servers', () {
      final hint = failedWith(turnServers: 0, iceHttpStatus: 403).failureHintAr;
      expect(hint, contains('مفيش سيرفر وسيط'));
      expect(hint, contains('403'));
    });

    test('سيرفر متاح بس مفيش relay محلي: المشكلة في الشبكة', () {
      final hint = failedWith(localRelay: 0).failureHintAr;
      expect(hint, contains('TURN'));
      expect(hint, contains('الشبكة'));
    });

    test('مفيش مرشحات من الطرف التاني: المشكلة في الإشارات', () {
      final hint = failedWith(remote: 0, answer: null).failureHintAr;
      expect(hint, contains('answer'));
      final hint2 = failedWith(
        remote: 0,
        answer: DateTime(2026, 12, 21, 12),
      ).failureHintAr;
      expect(hint2, contains('مرشحات'));
    });

    test('كل المسارات موجودة والاتصال فشل', () {
      final hint = failedWith().failureHintAr;
      expect(hint, contains('الاتصال فشل'));
    });

    test('مكالمة ناجحة ملهاش تلميح فشل', () {
      const ok = CallDiagnostics(endReason: 'hangup', turnServers: 4);
      expect(ok.failureHintAr, isEmpty);
    });
  });
}
