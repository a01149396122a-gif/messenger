import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_models.dart';
import 'package:messenger/features/calls/call_service.dart';

void main() {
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
}
