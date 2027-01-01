import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_kit_service.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_service.dart';

/// حراس مسار الإشارات والحالات: كل تست هنا بيقفل عيب كان بيبان للمستخدم
/// في مكالمة حقيقية (حالة غلط في السجل، مرشحين بيضيعوا، طلبات زيادة).
void main() {
  group('bye على مكالمة لسه ما اتقبلتش', () {
    test('أنا المستقبل والمتصل قفل قبل ما أرد = مكالمة فائتة', () {
      // قبل كده كانت بتتكتب ended، فالسجل والشاشة يقولوا «انتهت المكالمة»
      // على مكالمة محدش رد عليها.
      expect(
        endStatusForBye(CallPhase.incoming, answered: false),
        'missed',
      );
    });

    test('اتقبلت خلاص: أي bye بعد كده نهاية عادية', () {
      expect(endStatusForBye(CallPhase.incoming, answered: true), 'ended');
      expect(endStatusForBye(CallPhase.active, answered: true), 'ended');
    });

    test('أنا المتصل: bye معناها إن الطرف التاني قفل/انتهت', () {
      expect(endStatusForBye(CallPhase.outgoing, answered: false), 'ended');
      expect(endStatusForBye(CallPhase.connecting, answered: false), 'ended');
    });
  });

  group('بث الإشارة على chat:<id>', () {
    // شاشة المحادثة والمكالمة ممكن يكونوا مشتركين على نفس الـtopic في نفس
    // اللحظة. السيرفر بيبعت الحدث لكل اشتراك، فكل اشتراك لازم يفلتر لوحده
    // — التست ده بيقفل الفلتر نفسه (مرتين، زي اشتراكين).
    final event = <String, dynamic>{
      'call_id': 'call-1',
      'signal_id': 7,
      'kind': 'offer',
      'from_user': 'user-a',
    };

    test('نفس الحدث بيتقبل من اشتراكين في نفس الوقت', () {
      expect(
        isSignalForCall(payload: event, callId: 'call-1', myUid: 'user-b'),
        isTrue,
      );
      expect(
        isSignalForCall(payload: event, callId: 'call-1', myUid: 'user-b'),
        isTrue,
      );
    });

    test('إشارتنا إحنا مش بنطبقها تاني', () {
      expect(
        isSignalForCall(payload: event, callId: 'call-1', myUid: 'user-a'),
        isFalse,
      );
    });

    test('إشارة مكالمة تانية أو مفيش مكالمة: مرفوضة', () {
      expect(
        isSignalForCall(payload: event, callId: 'call-2', myUid: 'user-b'),
        isFalse,
      );
      expect(
        isSignalForCall(payload: event, callId: null, myUid: 'user-b'),
        isFalse,
      );
      expect(
        isSignalForCall(payload: event, callId: '', myUid: 'user-b'),
        isFalse,
      );
    });
  });

  group('معدل قراءة صف المكالمة', () {
    test('وقت الرنين والتوصيل أسرع من المكالمة الجارية', () {
      final ringing = statusPollInterval(CallPhase.incoming);
      final connecting = statusPollInterval(CallPhase.connecting);
      final active = statusPollInterval(CallPhase.active);
      expect(ringing.inMilliseconds, lessThanOrEqualTo(2000));
      expect(connecting.inMilliseconds, lessThanOrEqualTo(2000));
      // المكالمة الجارية: البث هو الأساس، والقراءة شبكة أمان رخيصة.
      expect(active.inMilliseconds, greaterThanOrEqualTo(4000));
    });

    test('مفيش قراءة أسرع من ثانية واحدة في أي مرحلة', () {
      for (final phase in CallPhase.values) {
        expect(
          statusPollInterval(phase).inMilliseconds,
          greaterThanOrEqualTo(1000),
          reason: 'المرحلة $phase',
        );
      }
    });
  });

  group('إعدادات ICE', () {
    final stun = <Map<String, dynamic>>[
      <String, dynamic>{'urls': 'stun:stun.l.google.com:19302'},
    ];
    final turn = <Map<String, dynamic>>[
      <String, dynamic>{'urls': 'turn:relay.example:443'},
    ];

    test('بيانات موبايل: relay إجباري وTURN موجود من أول لحظة', () {
      final config = CallService.iceConfiguration(
        stun: stun,
        turn: turn,
        relayOnly: true,
        includeTurn: true,
        full: true,
      );
      expect(config['iceTransportPolicy'], 'relay');
      expect((config['iceServers'] as List).length, 2);
      expect(config['bundlePolicy'], 'max-bundle');
      expect(config['rtcpMuxPolicy'], 'require');
    });

    test('واي فاي: المباشر الأول من غير TURN', () {
      final config = CallService.iceConfiguration(
        stun: stun,
        turn: turn,
        relayOnly: false,
      );
      expect(config['iceTransportPolicy'], 'all');
      expect((config['iceServers'] as List).length, 1);
    });

    test('الترقية لـTURN بتحافظ على سياسة relay', () {
      // العيب اللي التست ده بيقفله: setConfiguration في مسار الترقية كان
      // بيبعت iceServers لوحدهم، فـiceTransportPolicy بيرجع 'all' على
      // بيانات الموبايل.
      final config = CallService.iceConfiguration(
        stun: stun,
        turn: turn,
        relayOnly: true,
        includeTurn: true,
      );
      expect(config['iceTransportPolicy'], 'relay');
      expect((config['iceServers'] as List).length, 2);
      // الإعداد الجزئي مابيغيّرش bundlePolicy/rtcpMuxPolicy بعد الإنشاء.
      expect(config.containsKey('bundlePolicy'), isFalse);
      expect(config.containsKey('rtcpMuxPolicy'), isFalse);
    });
  });

  group('مرشحين محليين فشلت كتابتهم', () {
    Map<String, dynamic> c(int i) => <String, dynamic>{'candidate': 'c$i'};

    test('المرشحين اللي ما اتبعتوش بيرجعوا قبل الجداد', () {
      final merged = mergeUnsentCandidates(
        pending: <Map<String, dynamic>>[c(3)],
        unsent: <Map<String, dynamic>>[c(1), c(2)],
      );
      expect(
        merged.map((e) => e['candidate']).toList(),
        <String>['c1', 'c2', 'c3'],
      );
    });

    test('مفيش فشل: القايمة زي ما هي', () {
      final pending = <Map<String, dynamic>>[c(1), c(2)];
      expect(
        mergeUnsentCandidates(
          pending: pending,
          unsent: const <Map<String, dynamic>>[],
        ),
        pending,
      );
    });

    test('سقف: القايمة ما تكبرش بلا نهاية وبنحتفظ بالأحدث', () {
      final merged = mergeUnsentCandidates(
        pending: List<Map<String, dynamic>>.generate(5, (i) => c(100 + i)),
        unsent: List<Map<String, dynamic>>.generate(5, (i) => c(i)),
        max: 6,
      );
      expect(merged.length, 6);
      expect(merged.first['candidate'], 'c4');
      expect(merged.last['candidate'], 'c104');
    });
  });

  group('رقم المكالمة من شاشة النظام', () {
    test('الـextra أولى لأنه فيه رقم المكالمة بتاعنا', () {
      expect(
        CallKitService.callIdOf(
          extra: <String, dynamic>{'call_id': 'call-1'},
          fallback: 'plugin-id',
        ),
        'call-1',
      );
    });

    test('من غير extra بنرجع لرقم البلجن', () {
      expect(CallKitService.callIdOf(fallback: 'plugin-id'), 'plugin-id');
    });

    test('حدث ناقص بيرجع نص فاضي مش كراش', () {
      expect(CallKitService.callIdOf(), '');
      expect(
        CallKitService.callIdOf(extra: <String, dynamic>{'call_id': ''}),
        '',
      );
      expect(
        CallKitService.callIdOf(extra: <String, dynamic>{'call_id': 42}),
        '',
      );
    });
  });

  _stuckCallGroup();
}

// ---------------------------------------------------------------------------
// مكالمة عالقة بتمنع كل مكالمة جاية (٢٥٧ / ٢)
//
// الأعراض: B اتصل بـA، مفيش رنين ظهر عند A خالص، وA كان لسه عنده مكالمة
// قديمة عالقة. الكود كان بيعتبر «المرحلة مش idle» = «مشغول» وبيرفض كل
// مكالمة جاية تلقائيًا من غير ما حد يشوف حاجة.
// ---------------------------------------------------------------------------
void _stuckCallGroup() {
  CallSession row({
    required CallStatus status,
    required DateTime startedAt,
    DateTime? expiresAt,
  }) =>
      CallSession(
        id: 'call-stuck',
        chatId: 'chat-1',
        callerId: 'me',
        calleeId: 'peer-b',
        status: status,
        startedAt: startedAt,
        expiresAt: expiresAt,
      );

  CallSignalRow sig(int id, String kind) => CallSignalRow(
        id: id,
        callId: 'call-1',
        fromUser: 'peer-b',
        kind: kind,
        payload: const <String, dynamic>{},
        createdAt: DateTime(2026, 12, 26),
      );

  group('مكالمة عالقة مش «مشغول»', () {
    test('صف مقفول: مفيش مكالمة، لازم نستقبل الجديدة', () {
      final now = DateTime(2026, 12, 26, 12);
      for (final status in <CallStatus>[
        CallStatus.ended,
        CallStatus.missed,
        CallStatus.declined,
        CallStatus.failed,
      ]) {
        expect(
          callRowStillAlive(
            row(
              status: status,
              startedAt: now.subtract(const Duration(minutes: 3)),
            ),
            now: now,
          ),
          isFalse,
          reason: 'الحالة $status مقفولة',
        );
      }
    });

    test('صف رنين خلص وقته: مفيش مكالمة', () {
      final now = DateTime(2026, 12, 26, 12);
      expect(
        callRowStillAlive(
          row(
            status: CallStatus.ringing,
            startedAt: now.subtract(const Duration(seconds: 90)),
            expiresAt: now.subtract(const Duration(seconds: 30)),
          ),
          now: now,
        ),
        isFalse,
      );
    });

    test('صف مفتوح فعلًا: لسه مشغول', () {
      final now = DateTime(2026, 12, 26, 12);
      expect(
        callRowStillAlive(
          row(status: CallStatus.accepted, startedAt: now),
          now: now,
        ),
        isTrue,
      );
      expect(
        callRowStillAlive(
          row(
            status: CallStatus.ringing,
            startedAt: now,
            expiresAt: now.add(const Duration(seconds: 30)),
          ),
          now: now,
        ),
        isTrue,
      );
    });

    test('مفيش صف خالص: مش مشغول', () {
      expect(
        callRowStillAlive(null, now: DateTime(2026, 12, 26, 12)),
        isFalse,
      );
    });
  });

  group('إشارات قبل الـpeer connection', () {
    test('ringing وbye ليهم معنى من غير اتصال', () {
      expect(signalAppliesWithoutPeer(sig(1, 'ringing')), isTrue);
      expect(signalAppliesWithoutPeer(sig(2, 'bye')), isTrue);
    });

    test('offer وanswer وice بتستنى الاتصال', () {
      for (final kind in <String>['offer', 'answer', 'ice']) {
        expect(
          signalAppliesWithoutPeer(sig(3, kind)),
          isFalse,
          reason: 'الإشارة $kind مالهاش معنى من غير peer',
        );
      }
    });
  });
}
