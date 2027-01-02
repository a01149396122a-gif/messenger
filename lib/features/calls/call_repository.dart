import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/peer_name_cache.dart';
import 'call_models.dart';

/// كل قراءة/كتابة المكالمات.
///
/// الجداول محمية بـ RLS: طرفي المكالمة بس يقدروا يقرأوا، والمتصل هو اللي
/// ينشئ الصف، وأي إشارة لازم تيجي من طرف في المكالمة.
/// المدخل ده مخفي عندي؟ (اللي أنا طرف فيه بس هو اللي بيتشيّك)
bool callHiddenForMe(Map<String, dynamic> row, String me) {
  final Object? caller = row['caller_id'];
  if (caller == me) return row['hidden_for_caller'] == true;
  if (row['callee_id'] == me) return row['hidden_for_callee'] == true;
  return false;
}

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

  /// أي مكالمة رنين قديمة (أكتر من ٦٠ ثانية) ليّا بتتقفل «فائتة / مفيش رد».
  ///
  /// من غير ده صف رنين معلّق بيفضل في الجدول للأبد، وأي مكالمة جديدة بتلاقي
  /// «مشغول». بنقفلها في أي محادثة (أنا متصل أو مستقبل)، والنداء بيحصل عند
  /// بدء مكالمة جديدة، فمش محتاجين كرون على السيرفر.
  /// نبضة أثناء المكالمة: بتحرّك `updated_at` فالسيرفر يعرف إن الطرفين
  /// لسه موجودين. لو التاب اتقفل النبضة بتقف، والكنس بيقفل الصف.
  Future<void> heartbeat(String callId) async {
    if (callId.isEmpty) return;
    try {
      await _db.from('call_sessions').update({
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }).eq('id', callId);
    } catch (_) {
      // شبكة وقعت لحظة: النبضة الجاية بعد ٢٠ ثانية
    }
  }

  Future<void> closeStaleCalls({String? chatId}) async {
    final me = myUid;
    if (me == null) return;
    final now = DateTime.now().toUtc().toIso8601String();
    final cutoff = DateTime.now()
        .toUtc()
        .subtract(const Duration(seconds: 60)) // design-lint: ok (مؤقت أو مهلة، مش حركة)
        .toIso8601String();
    try {
      var query = _db.from('call_sessions').update({
        'status': 'missed',
        'ended_at': now,
        'ended_by': me,
        'end_reason': 'no_answer',
      });
      if (chatId != null) query = query.eq('chat_id', chatId);
      await query
          .eq('status', 'ringing')
          .lt('started_at', cutoff)
          .or('caller_id.eq.$me,callee_id.eq.$me');
      // ونفس الحكاية للمكالمات المتصلة اللي صاحبها اختفى (تاب اتقفل):
      // مفيش نبضة من ٩٠ ثانية يبقى مفيش حد في المكالمة.
      var live = _db.from('call_sessions').update({
        'status': 'ended',
        'ended_at': now,
        'end_reason': 'stale',
      });
      if (chatId != null) live = live.eq('chat_id', chatId);
      await live
          .eq('status', 'accepted')
          .lt('updated_at', DateTime.now()
              .toUtc()
              .subtract(const Duration(seconds: 90)) // design-lint: ok (مؤقت أو مهلة، مش حركة)
              .toIso8601String())
          .or('caller_id.eq.$me,callee_id.eq.$me');
    } catch (_) {
      // لو فشل (شبكة مثلًا) بنكمل: الصف القديم هيتقفل في المحاولة الجاية
    }
  }

  /// بيسجّل مكالمة اتلغت قبل ما صفها يتكتب (المستخدم لغى وهو لسه في إذن
  /// المايك أو قبل ما الرنين يبدأ). الصف بيدخل مقفول من الأول، فمفيش
  /// إشعار رنين للمستقبل — البوش بيفلتر على `status = ringing` بس.
  Future<void> logCancelledCall({
    required String chatId,
    required String calleeId,
  }) async {
    final me = myUid;
    if (me == null || chatId.isEmpty || calleeId.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.from('call_sessions').insert(<String, dynamic>{
      'chat_id': chatId,
      'caller_id': me,
      'callee_id': calleeId,
      'kind': 'audio',
      'status': 'missed',
      'ended_at': now,
      'ended_by': me,
      'end_reason': 'canceled',
    });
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

  /// مكالمة جاية عليّ ولسه بترن (أنا المستقبل).
  ///
  /// البث على `user:<uid>` بيوصل عادة، بس لو اتأخر أو ضاع (قناة لسه بتشترك،
  /// شبكة قطعت، الريل تايم واقع) الجدول هو المصدر المضمون: الاستعلام ده
  /// بيتكرر كل كام ثانية والمكالمة الواردة بتظهر منه.
  Future<CallSession?>? _incomingInFlight;

  Future<CallSession?> incomingRinging() {
    // طلب واحد في الهوا: الشاشة والمؤقت ممكن يسألوا في نفس اللحظة.
    final existing = _incomingInFlight;
    if (existing != null) return existing;
    final future = _incomingRingingUncached();
    _incomingInFlight = future;
    future.whenComplete(() {
      if (identical(_incomingInFlight, future)) _incomingInFlight = null;
    });
    return future;
  }

  Future<CallSession?> _incomingRingingUncached() async {
    final me = myUid;
    if (me == null) return null;
    final rows = await _db
        .from('call_sessions')
        .select()
        .eq('callee_id', me)
        .eq('status', 'ringing')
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
    // select بعد التحديث: لو RLS منعت الصف (أو الصف مش موجود) PostgREST
    // بيرجع نجاح من غير أي صف، والكود كان بيكمّل كأن القبول اتسجل. بنرمي
    // استثناء بدل السكوت عشان الشاشة تقول للمستخدم إن الرد مش اتسجل.
    final rows =
        await _db.from('call_sessions').update(patch).eq('id', callId).select('id');
    if ((rows as List).isEmpty) {
      throw StateError('call_session_update_blocked');
    }
  }

  /// آخر المكالمات بتاعتي (صادرة وواردة) من الأحدث.
  ///
  /// بترجع صفحة واحدة بس: السجل في التطبيق بيطلب `offset` أكبر لما المستخدم
  /// يضغط «عرض المزيد». قبل كده كان فيه سقف ٥٠ صف من غير ترقيم، فأي مكالمة
  /// أقدم من كده كانت بتختفي من السجل خالص (مكالمة فائتة مثلًا).
  Future<List<CallSession>> recentCalls({int limit = 50, int offset = 0}) async {
    final me = myUid;
    if (me == null) return const <CallSession>[];
    final rows = await _db
        .from('call_sessions')
        .select()
        .or('caller_id.eq.$me,callee_id.eq.$me')
        .order('started_at', ascending: false)
        .range(offset, offset + limit - 1);
    // الفلترة في السيرفر (RLS) هي الحكم؛ السطر ده احتياطي لو الـpolicy لسه
    // ما اتنفّذتش على القاعدة. من غيره «حذفت» بيبان وهو لسه بيوصل.
    return (rows as List)
        .map((row) => Map<String, dynamic>.from(row as Map))
        .where((row) => !callHiddenForMe(row, me))
        .map(CallSession.fromMap)
        .toList();
  }

  /// حذف مدخل من سجل المكالمات **عند صاحبه بس**.
  ///
  /// الصف واحد للطرفين، فالحذف المباشر بيمسحه عند الاتنين. الدالة بتعلّم
  /// عمود الإخفاء بتاع المستخدم الحالي (`hidden_for_caller`/`hidden_for_callee`)،
  /// والـRLS بتستثني المخفي من أي `select`.
  Future<void> hideCallForMe(String callId) async {
    if (callId.isEmpty) return;
    await _db.rpc('hide_call_for_me', params: <String, dynamic>{'p_call': callId});
  }

  /// عدد المكالمات الفائتة في محادثة (اللي أنا المستقبل فيها).
  ///
  /// **مش متوصّل بأي شاشة عن قصد.** `call_sessions` مفيهاش علامة «شوفتها»،
  /// فالرقم ده بيكبر للأبد ومابيتصفّرش لما المستخدم يفتح المحادثة أو السجل —
  /// شارة مبنية عليه هتفضل ظاهرة ومش هتتشال أبدًا، وده أسوأ من مفيش شارة.
  /// التوصيل محتاج عمود `seen_at` (أو `last_read_at`) في الجدول وباتش على
  /// السيرفر، مش تعديل عميل.
  Future<int> missedCount({required String chatId}) async {
    final me = myUid;
    if (me == null) return 0;
    try {
      final rows = await _db
          .from('call_sessions')
          .select('id')
          .eq('chat_id', chatId)
          .eq('callee_id', me)
          .eq('status', 'missed')
          .limit(50);
      return (rows as List).length;
    } catch (_) {
      return 0;
    }
  }

  /// أسماء أصحاب المكالمات (من profiles_public، نفس مصدر أسماء الشات).
  Future<Map<String, String>> namesFor(Iterable<String> uids) async {
    final ids = uids.where((id) => id.isNotEmpty).toSet().toList();
    if (ids.isEmpty) return const <String, String>{};
    final rows = await _db
        .from('profiles_public')
        .select('id, display_name, username')
        .inFilter('id', ids);
    final out = <String, String>{};
    for (final row in rows as List) {
      final map = Map<String, dynamic>.from(row as Map);
      final id = map['id'] as String?;
      if (id == null) continue;
      final name = (map['display_name'] as String?)?.trim() ?? '';
      final username = (map['username'] as String?)?.trim() ?? '';
      out[id] = name.isNotEmpty ? name : username;
    }
    // الاسم ده اتقرا خلاص: بنحفظه على الجهاز عشان المكالمة الجاية تبقى
    // باسم من أول لحظة بدل ما تستنى نفس الرحلة (~٥٠٠ مللي مقاسة)،
    // وعشان معالج البوش يقدر يستخدمه وهو مالوش جلسة.
    unawaited(PeerNameCache.instance.remember(out));
    return out;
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
