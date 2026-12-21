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

    test('بيانات موبايل بتغلب الواي فاي لو الاتنين موجودين', () {
      expect(
        networkKindFromNames(<String>['wlan0', 'rmnet_data1']),
        CallNetworkKind.cellular,
      );
    });

    test('مفيش واجهات معروفة = unknown', () {
      expect(networkKindFromNames(<String>['lo', 'xyz']), CallNetworkKind.unknown);
    });
  });

  group('إعدادات ICE', () {
    test('على بيانات الموبايل: relay إجباري', () {
      final policy = CallIcePolicy.forNetwork(CallNetworkKind.cellular);
      expect(policy.relayOnly, isTrue);
    });

    test('على الواي فاي والشبكة المجهولة: بنجرب المباشر الأول', () {
      expect(CallIcePolicy.forNetwork(CallNetworkKind.wifi).relayOnly, isFalse);
      expect(CallIcePolicy.forNetwork(CallNetworkKind.unknown).relayOnly, isFalse);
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
}
