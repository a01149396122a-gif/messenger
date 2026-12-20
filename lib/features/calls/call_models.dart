/// نماذج المكالمة الصوتية.
///
/// الجداول في `supabase/patch_079_voice_calls.sql`:
///   call_sessions — صف لكل مكالمة، من الرنين لآخر حالة.
///   call_signals  — offer / answer / ice / bye.
///
/// مفيش أي محتوى مكالمة هنا: الإشارات SDP ومرشحات ICE وبس.
library;

/// حالات المكالمة زي ما هي متعرّفة في القيد على الجدول.
enum CallStatus { ringing, accepted, declined, ended, missed, failed }

CallStatus callStatusFrom(String? value) {
  switch (value) {
    case 'accepted':
      return CallStatus.accepted;
    case 'declined':
      return CallStatus.declined;
    case 'ended':
      return CallStatus.ended;
    case 'missed':
      return CallStatus.missed;
    case 'failed':
      return CallStatus.failed;
    default:
      return CallStatus.ringing;
  }
}

/// صف من `call_sessions`.
class CallSession {
  const CallSession({
    required this.id,
    required this.chatId,
    required this.callerId,
    required this.calleeId,
    required this.status,
    required this.startedAt,
    this.expiresAt,
    this.answeredAt,
    this.endedAt,
    this.endReason,
    this.usedRelay,
    this.durationSeconds,
  });

  final String id;
  final String chatId;
  final String callerId;
  final String calleeId;
  final CallStatus status;
  final DateTime startedAt;

  /// آخر لحظة مسموح فيها بالرنين. بعدها العرض متأخر ومش بنعرضه.
  final DateTime? expiresAt;
  final DateTime? answeredAt;
  final DateTime? endedAt;
  final String? endReason;

  /// الاتصال عدّى على سيرفر TURN (relay) مش مباشر.
  final bool? usedRelay;

  /// مدة المكالمة بالثواني زي ما اتسجلت بعد ما خلصت.
  final int? durationSeconds;

  /// العرض فات وقته خلاص.
  bool get isExpired {
    final until = expiresAt;
    return until != null && DateTime.now().isAfter(until);
  }

  /// المكالمة خلصت خلاص ومينفعش يتعمل عليها حاجة.
  bool get isClosed =>
      status == CallStatus.declined ||
      status == CallStatus.ended ||
      status == CallStatus.missed ||
      status == CallStatus.failed;

  bool isMine(String uid) => callerId == uid || calleeId == uid;

  String peerOf(String uid) => callerId == uid ? calleeId : callerId;

  factory CallSession.fromMap(Map<String, dynamic> map) {
    return CallSession(
      id: map['id'] as String,
      chatId: map['chat_id'] as String,
      callerId: map['caller_id'] as String,
      calleeId: map['callee_id'] as String,
      status: callStatusFrom(map['status'] as String?),
      startedAt: _time(map['started_at']) ?? DateTime.now(),
      expiresAt: _time(map['expires_at']),
      answeredAt: _time(map['answered_at']),
      endedAt: _time(map['ended_at']),
      endReason: map['end_reason'] as String?,
      usedRelay: map['used_relay'] as bool?,
      durationSeconds: (map['duration_seconds'] as num?)?.toInt(),
    );
  }

  static DateTime? _time(Object? value) {
    if (value is String) return DateTime.tryParse(value)?.toLocal();
    return null;
  }
}

/// صف من `call_signals`.
class CallSignalRow {
  const CallSignalRow({
    required this.id,
    required this.callId,
    required this.fromUser,
    required this.kind,
    required this.payload,
    required this.createdAt,
  });

  final int id;
  final String callId;
  final String fromUser;

  /// offer / answer / ice / bye
  final String kind;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  factory CallSignalRow.fromMap(Map<String, dynamic> map) {
    final rawPayload = map['payload'];
    return CallSignalRow(
      id: (map['id'] as num).toInt(),
      callId: map['call_id'] as String,
      fromUser: (map['from_user'] as String?) ?? '',
      kind: (map['kind'] as String?) ?? '',
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const <String, dynamic>{},
      createdAt: CallSession._time(map['created_at']) ?? DateTime.now(),
    );
  }
}
