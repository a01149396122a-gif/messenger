import 'package:supabase_flutter/supabase_flutter.dart';

import 'call_models.dart';

/// كل قراءة/كتابة المكالمات.
///
/// الجداول محمية بـ RLS: طرفي المكالمة بس يقدروا يقرأوا، والمتصل هو اللي
/// ينشئ الصف، وأي إشارة لازم تيجي من طرف في المكالمة.
class CallRepository {
  CallRepository({SupabaseClient? db}) : _override = db;

  /// اتصال جاهز بيتحط في الاختبارات، وإلا بناخد اتصال التطبيق وقت الاستخدام
  /// (مش وقت الإنشاء — عشان الاختبارات اللي مش بتفتح Supabase تشتغل).
  final SupabaseClient? _override;

  SupabaseClient get _db => _override ?? Supabase.instance.client;

  String? get myUid => _db.auth.currentUser?.id;

  /// بتبدأ مكالمة جديدة بحالة "رنين". لو فيه مكالمة قديمة معلّقة في نفس
  /// المحادثة بنقفلها الأول (التطبيق ممكن يتقفل وهو بيرن).
  Future<CallSession> startCall({
    required String chatId,
    required String calleeId,
  }) async {
    final me = myUid;
    if (me == null) throw StateError('not signed in');
    await closeStaleCalls(chatId: chatId);
    final row = await _db
        .from('call_sessions')
        .insert({
          'chat_id': chatId,
          'caller_id': me,
          'callee_id': calleeId,
          'kind': 'audio',
          'status': 'ringing',
        })
        .select()
        .single();
    return CallSession.fromMap(Map<String, dynamic>.from(row));
  }

  /// أي مكالمة رنين قديمة (أكتر من ٩٠ ثانية) في المحادثة دي بتتقفل.
  /// من غير ده صف معلّق بيمنع أي مكالمة جديدة توصل.
  Future<void> closeStaleCalls({required String chatId}) async {
    final cutoff = DateTime.now()
        .toUtc()
        .subtract(const Duration(seconds: 90)) // design-lint: ok
        .toIso8601String();
    try {
      await _db
          .from('call_sessions')
          .update({
            'status': 'ended',
            'ended_at': DateTime.now().toUtc().toIso8601String(),
            'end_reason': 'stale',
          })
          .eq('chat_id', chatId)
          .eq('status', 'ringing')
          .lt('started_at', cutoff);
    } catch (_) {
      // لو فشل (شبكة مثلًا) بنكمل: الصف القديم هيتقفل في المحاولة الجاية
    }
  }

  Future<CallSession?> loadCall(String callId) async {
    final row = await _db
        .from('call_sessions')
        .select()
        .eq('id', callId)
        .maybeSingle();
    if (row == null) return null;
    return CallSession.fromMap(Map<String, dynamic>.from(row));
  }

  /// مكالمة شغالة (رنين أو جارية) أنا طرف فيها — بتستخدم عند فتح التطبيق
  /// عشان نرجع الشاشة لو التطبيق اتقفل في نص مكالمة.
  Future<CallSession?> myOpenCall() async {
    final me = myUid;
    if (me == null) return null;
    final rows = await _db
        .from('call_sessions')
        .select()
        .or('caller_id.eq.$me,callee_id.eq.$me')
        .inFilter('status', ['ringing', 'accepted'])
        .order('started_at', ascending: false)
        .limit(1);
    final list = rows as List;
    if (list.isEmpty) return null;
    return CallSession.fromMap(Map<String, dynamic>.from(list.first as Map));
  }

  Future<void> updateStatus({
    required String callId,
    required String status,
    String? reason,
  }) async {
    final me = myUid;
    final now = DateTime.now().toUtc().toIso8601String();
    final patch = <String, dynamic>{'status': status};
    if (status == 'accepted') patch['answered_at'] = now;
    if (status == 'ended' ||
        status == 'declined' ||
        status == 'missed' ||
        status == 'failed') {
      patch['ended_at'] = now;
      patch['ended_by'] = me;
      if (reason != null) patch['end_reason'] = reason;
    }
    await _db.from('call_sessions').update(patch).eq('id', callId);
  }

  /// إحصاءات الاتصال بعد ما يخلص: هل عدّى على relay، البروتوكول، البايتات
  /// والمدة. بتتكتب مرة واحدة من أي طرف، والفشل فيها مش مؤثر.
  Future<void> saveStats({
    required String callId,
    required bool usedRelay,
    required int seconds,
    String? transport,
    int? audioBytes,
  }) async {
    try {
      await _db.from('call_sessions').update(<String, dynamic>{
        'used_relay': usedRelay,
        'duration_seconds': seconds,
        if (transport != null) 'transport': transport,
        if (audioBytes != null) 'audio_bytes': audioBytes,
      }).eq('id', callId);
    } catch (_) {
      // إحصاءات بس — مش بنكسر المكالمة عشانها
    }
  }

  /// إشارة WebRTC. البث مش من هنا: تريجر على السيرفر هو اللي بيبعت
  /// `call_signal` على قناة المحادثة (البث من العميل محجوب عندنا).
  Future<void> sendSignal({
    required String callId,
    required String kind,
    Map<String, dynamic> payload = const <String, dynamic>{},
  }) async {
    final me = myUid;
    if (me == null) return;
    await _db.from('call_signals').insert({
      'call_id': callId,
      'from_user': me,
      'kind': kind,
      'payload': payload,
    });
  }

  /// إشارات المكالمة اللي بعد [afterId]، بالترتيب.
  /// السحب بالترتيب هو اللي بيضمن إن offer/answer/ICE ما يتلخبطوش.
  Future<List<CallSignalRow>> fetchSignals(
    String callId, {
    int afterId = 0,
  }) async {
    final rows = await _db
        .from('call_signals')
        .select()
        .eq('call_id', callId)
        .gt('id', afterId)
        .order('id', ascending: true);
    return (rows as List)
        .map((row) => CallSignalRow.fromMap(Map<String, dynamic>.from(row as Map)))
        .toList();
  }
}
