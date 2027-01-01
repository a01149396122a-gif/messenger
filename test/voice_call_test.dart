import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_service.dart';

void main() {
  test('إنهاء مكالمة متصلة = ended مش declined', () {
    expect(endStatusFor(CallPhase.incoming, answered: true), 'ended');
    expect(endStatusFor(CallPhase.connecting, answered: true), 'ended');
    expect(endStatusFor(CallPhase.active, answered: true), 'ended');
  });

  test('مؤقت الرنين مبقاش له حق يكتب missed بعد القبول', () {
    // لسه بيرن ومحدش رد: آه.
    expect(ringTimedOutAsMissed(CallPhase.incoming, answered: false), isTrue);
    // اتقبل (الصف عليه answered_at) أو الحالة سبقت الرنين: لأ.
    expect(ringTimedOutAsMissed(CallPhase.incoming, answered: true), isFalse);
    expect(ringTimedOutAsMissed(CallPhase.connecting, answered: false), isFalse);
    expect(ringTimedOutAsMissed(CallPhase.active, answered: true), isFalse);
  });

  test('declined للرفض قبل القبول بس، ومتصل قفل قبل الرد = missed', () {
    expect(endStatusFor(CallPhase.incoming, answered: false), 'declined');
    expect(endStatusFor(CallPhase.outgoing, answered: false), 'missed');
    expect(endStatusFor(CallPhase.active, answered: false), 'ended');
  });


  group('حالة المكالمة', () {
    test('كل القيم اللي بتيجي من السيرفر بتتحول صح', () {
      expect(callStatusFrom('ringing'), CallStatus.ringing);
      expect(callStatusFrom('accepted'), CallStatus.accepted);
      expect(callStatusFrom('declined'), CallStatus.declined);
      expect(callStatusFrom('ended'), CallStatus.ended);
      expect(callStatusFrom('missed'), CallStatus.missed);
      expect(callStatusFrom('failed'), CallStatus.failed);
    });

    test('قيمة غريبة أو فاضية بترجع رنين مش كراش', () {
      expect(callStatusFrom(null), CallStatus.ringing);
      expect(callStatusFrom(''), CallStatus.ringing);
      expect(callStatusFrom('حاجة تانية'), CallStatus.ringing);
    });
  });

  group('صف المكالمة', () {
    final map = <String, dynamic>{
      'id': 'call-1',
      'chat_id': 'chat-1',
      'caller_id': 'user-a',
      'callee_id': 'user-b',
      'status': 'accepted',
      'started_at': '2026-12-20T18:00:00Z',
      'answered_at': '2026-12-20T18:00:05Z',
      'ended_at': null,
      'end_reason': null,
    };

    test('بيقرا الأطراف والحالة والوقت', () {
      final call = CallSession.fromMap(map);
      expect(call.id, 'call-1');
      expect(call.chatId, 'chat-1');
      expect(call.status, CallStatus.accepted);
      expect(call.answeredAt, isNotNull);
      expect(call.endedAt, isNull);
      expect(call.isClosed, isFalse);
    });

    test('الطرف التاني بيتحدد من أي ناحية', () {
      final call = CallSession.fromMap(map);
      expect(call.peerOf('user-a'), 'user-b');
      expect(call.peerOf('user-b'), 'user-a');
      expect(call.isMine('user-a'), isTrue);
      expect(call.isMine('user-c'), isFalse);
    });

    test('الحالات المغلقة معروفة', () {
      for (final status in <String>['declined', 'ended', 'missed', 'failed']) {
        final call = CallSession.fromMap(<String, dynamic>{...map, 'status': status});
        expect(call.isClosed, isTrue, reason: status);
      }
    });

    test('إشارة بدون payload مش بتكسر', () {
      final row = CallSignalRow.fromMap(<String, dynamic>{
        'id': 7,
        'call_id': 'call-1',
        'from_user': 'user-a',
        'kind': 'ice',
        'created_at': '2026-12-20T18:00:01Z',
      });
      expect(row.id, 7);
      expect(row.kind, 'ice');
      expect(row.payload, isEmpty);
    });
  });

  group('ice servers', () {
    test('urls كنص أو كمصفوفة الاتنين بيتحولوا لنفس الشكل', () {
      final parsed = CallService.normalizeIceServers(<dynamic>[
        <String, dynamic>{'urls': 'stun:stun.example.com:19302'},
        <String, dynamic>{
          'urls': <String>['turn:a.example.com:80', 'turn:a.example.com:443'],
          'username': 'u',
          'credential': 'c',
        },
      ]);
      expect(parsed, hasLength(2));
      expect(parsed[0]['urls'], 'stun:stun.example.com:19302');
      expect(parsed[0].containsKey('username'), isFalse);
      expect(parsed[1]['urls'], hasLength(2));
      expect(parsed[1]['username'], 'u');
      expect(parsed[1]['credential'], 'c');
    });

    test('الشكل الحيّ من ice-servers (stun + turn + turns/tcp) بيتطبع صح', () {
      final parsed = CallService.normalizeIceServers(<dynamic>[
        <String, dynamic>{'urls': 'stun:stun.l.google.com:19302'},
        <String, dynamic>{
          'urls': <String>[
            'turn:turn.example.com:80',
            'turn:turn.example.com:80?transport=tcp',
            'turn:turn.example.com:443',
            'turns:turn.example.com:443?transport=tcp',
          ],
          'username': 'user-1',
          'credential': 'secret-1',
        },
      ]);
      expect(parsed, hasLength(2));
      final turn = parsed[1];
      final urls = (turn['urls'] as List).cast<String>();
      expect(urls, contains('turn:turn.example.com:80?transport=tcp'));
      expect(urls, contains('turns:turn.example.com:443?transport=tcp'));
      expect(turn['username'], 'user-1');
      expect(turn['credential'], 'secret-1');
    });

    test('رد فاضي أو غلط بيرجع ليستة فاضية بدل كراش', () {
      expect(CallService.normalizeIceServers(null), isEmpty);
      expect(CallService.normalizeIceServers('x'), isEmpty);
      expect(CallService.normalizeIceServers(<dynamic>[]), isEmpty);
      expect(
        CallService.normalizeIceServers(<dynamic>[
          <String, dynamic>{'urls': ''},
          <String, dynamic>{'urls': <String>[]},
          'نص مش map',
        ]),
        isEmpty,
      );
    });

    test('القائمة الاحتياطية فيها STUN على الأقل', () {
      expect(CallService.iceServers, isNotEmpty);
      final urls = CallService.iceServers
          .expand((server) => server['urls'] is String
              ? <String>[server['urls'] as String]
              : (server['urls'] as List).cast<String>())
          .toList();
      expect(urls.any((url) => url.startsWith('stun:')), isTrue);
    });
  });

  group('رسالة فشل البدء', () {
    test('مهلة الميكروفون ليها رسالة واضحة', () {
      final message = CallService.startErrorMessage(StateError('mic_timeout'));
      expect(message, contains('الميكروفون'));
    });

    test('إذن مرفوض وإذن مقفول الرسالة بتقول السبب', () {
      expect(
        CallService.startErrorMessage(Exception('NotAllowedError')),
        contains('مش سامح'),
      );
      expect(
        CallService.startErrorMessage(Exception('devices not found')),
        contains('مفيش ميكروفون'),
      );
    });

    test('خطأ مش معروف بيرجّع رسالة عامة مش نص تقني', () {
      expect(
        CallService.startErrorMessage(Exception('boom')),
        'مش قادر أبدأ المكالمة — جرّب تاني',
      );
    });
  });

  group('جودة المكالمة', () {
    test('تصنيف الجودة من RTT وفقد الباكت', () {
      expect(
        CallService.qualityFrom(rttSeconds: 0.05, lossPercent: 0),
        CallQuality.good,
      );
      expect(
        CallService.qualityFrom(rttSeconds: 0.3, lossPercent: 0),
        CallQuality.fair,
      );
      expect(
        CallService.qualityFrom(rttSeconds: 0.05, lossPercent: 5),
        CallQuality.fair,
      );
      expect(
        CallService.qualityFrom(rttSeconds: 0.7, lossPercent: 0),
        CallQuality.poor,
      );
      expect(
        CallService.qualityFrom(rttSeconds: 0.05, lossPercent: 12),
        CallQuality.poor,
      );
      expect(
        CallService.qualityFrom(rttSeconds: 0, lossPercent: 0),
        CallQuality.unknown,
      );
    });
  });

  group('حالة الواجهة', () {
    test('شاشة المكالمة بتفتح في المراحل اللي فيها مكالمة بس', () {
      const idle = CallUiState(phase: CallPhase.idle);
      const ringing = CallUiState(phase: CallPhase.outgoing);
      const incoming = CallUiState(phase: CallPhase.incoming);
      const connecting = CallUiState(phase: CallPhase.connecting);
      const active = CallUiState(phase: CallPhase.active);
      const ended = CallUiState(phase: CallPhase.ended);

      expect(idle.isBusy, isFalse);
      expect(ended.isBusy, isFalse);
      expect(ringing.isBusy, isTrue);
      expect(incoming.isBusy, isTrue);
      expect(connecting.isBusy, isTrue);
      expect(active.isBusy, isTrue);
    });

    test('copyWith بيغيّر المطلوب ويسيب الباقي', () {
      const base = CallUiState(
        phase: CallPhase.active,
        callId: 'call-1',
        chatId: 'chat-1',
        peerId: 'user-b',
        peerName: 'سارة',
        duration: Duration(seconds: 12),
      );
      final muted = base.copyWith(muted: true);
      expect(muted.muted, isTrue);
      expect(muted.peerName, 'سارة');
      expect(muted.duration, const Duration(seconds: 12));
      expect(muted.phase, CallPhase.active);
    });
  });

  group('كوتة TURN', () {
    test('عدّاد الشهر اللي فات بيتصفّر مع الشهر الجديد', () {
      final now = DateTime(2026, 12, 21, 8, 0);
      expect(
        CallService.turnBytesForMonth(
          storedMonth: '2026-11',
          storedBytes: 500 * 1024 * 1024,
          now: now,
        ),
        0,
      );
      expect(
        CallService.turnBytesForMonth(
          storedMonth: '2026-12',
          storedBytes: 1234,
          now: now,
        ),
        1234,
      );
      // مفتاح ناقص (تحديث من نسخة قديمة) بيتعامل كشهر جديد.
      expect(
        CallService.turnBytesForMonth(
          storedMonth: null,
          storedBytes: 999,
          now: now,
        ),
        0,
      );
      // نفس رقم الشهر في سنة تانية مش نفس الشهر.
      expect(
        CallService.turnBytesForMonth(
          storedMonth: '2025-12',
          storedBytes: 999,
          now: now,
        ),
        0,
      );
    });

    test('خلوص الكوتة مايقفلش TURN خالص', () {
      // الكوتة مش من شروط الـescalation: فيه سيرفر وسيط = بنجربه بعد المباشر.
      expect(
        CallService.shouldEscalateToTurn(
          usingTurn: false,
          hasTurnServers: true,
        ),
        isTrue,
      );
      expect(
        CallService.shouldEscalateToTurn(
          usingTurn: false,
          hasTurnServers: false,
        ),
        isFalse,
      );
      expect(
        CallService.shouldEscalateToTurn(
          usingTurn: true,
          hasTurnServers: true,
        ),
        isFalse,
      );
    });

    test('مهلة الـescalation أقصر من مهلة الاتصال الكاملة', () {
      expect(CallService.turnEscalationDelay.inSeconds, 3);
      expect(
        CallService.turnEscalationDelay.inSeconds,
        lessThan(CallService.connectTimeout.inSeconds),
      );
    });
  });
}
