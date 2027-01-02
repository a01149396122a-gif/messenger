import 'package:audio_session/audio_session.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'call_diagnostics.dart';
import 'call_kit_service.dart';
import 'call_models.dart';
import 'call_network.dart';
import 'call_ringer.dart';
import 'call_repository.dart';
import '../../core/timeouts.dart';
import '../../data/crash_reporting.dart';
import '../../data/peer_name_cache.dart';
import '../../data/session_expiry.dart';
import '../../data/user_realtime.dart';
import '../../data/wall_clock.dart';
import '../../data/page_visibility_io.dart'
    if (dart.library.js_interop) '../../data/page_visibility_web.dart';

/// مراحل شاشة المكالمة.
enum CallPhase { idle, outgoing, incoming, connecting, active, ended }

/// جودة المكالمة زي ما بتبان للمستخدم (من RTT وفقد الباكت).
enum CallQuality { unknown, good, fair, poor }

/// حالة المكالمة اللي الشاشة بتعرضها.
@immutable
class CallUiState {
  const CallUiState({
    required this.phase,
    this.callId,
    this.chatId,
    this.peerId,
    this.peerName = '',
    this.peerAvatar,
    this.muted = false,
    this.speakerOn = false,
    this.duration = Duration.zero,
    this.note = '',
    this.canFallback = false,
    this.canRetry = false,
    this.micError = '',
    this.turnUnavailable = false,
    this.audioWarning = '',
    this.quality = CallQuality.unknown,
    this.closeNow = false,
  });

  final CallPhase phase;
  final String? callId;
  final String? chatId;
  final String? peerId;
  final String peerName;

  /// مسار صورة الطرف التاني (`avatar/<uid>/<file>`) لو معروف وقت البدء.
  /// لو null، الشاشة بتجيبه من AvatarStore بالـ uid.
  final String? peerAvatar;
  final bool muted;
  final bool speakerOn;
  final Duration duration;

  /// نص الحالة اللي تحت الاسم ("بيرن…"، "مفيش رد"، "انقطع الاتصال").
  final String note;

  /// الاتصال فشل من غير relay: نقترح رسالة صوتية بدل ما نفضل نحاول.
  final bool canFallback;

  /// ينفع نجرّب تاني؟ (مرفوضة أو فائتة أو اتصال فشل). الشاشة بتعرض زرار
  /// «جرّب تاني» وبتفضل مفتوحة لحد ما المستخدم يقرر.
  final bool canRetry;

  /// سبب فشل المايك والمكالمة لسه بترن. بيتعرض كتحذير صغير مع خيار
  /// «استمر بدون مايك»، مش كنهاية للمكالمة.
  final String micError;

  /// فيه حاجة المستخدم يعملها على شاشة النهاية؟ لو آه الشاشة مابتقفلش
  /// لوحدها.
  bool get offersAction => canRetry || canFallback;

  /// مفيش سيرفر وسيط متاح (كوتة خلصت أو الخدمة مقفولة): بنقول للمستخدم
  /// إن المكالمة ممكن تفشل على شبكات مقفولة. مش بنعرض أي رقم كوتة.
  final bool turnUnavailable;

  /// الاتصال تم بس مفيش صوت واصل من الطرف التاني (ولا بايت واحد من
  /// `inbound-rtp` بعد المهلة). بيتعرض كتحذير صريح في شاشة المكالمة بدل ما
  /// المستخدم يفضل مستني من غير ما يعرف السبب.
  final String audioWarning;

  /// جودة المكالمة من إحصاءات WebRTC (بتظهر كمؤشر صغير وقت المكالمة).
  final CallQuality quality;

  /// الشاشة تقفل على طول من غير مهلة الانتظار.
  ///
  /// المستخدم لغى أو أنهى بنفسه: الواجهة بتتغيّر وتقفل من أول ضغطة، والطلب
  /// بيكمل في الخلفية. قبل كده كانت الشاشة تفضل ثانيتين على «اتلغت» والزرار
  /// يبان كأنه ما اشتغلش، فيدوس تاني.
  final bool closeNow;

  bool get isBusy =>
      phase == CallPhase.outgoing ||
      phase == CallPhase.incoming ||
      phase == CallPhase.connecting ||
      phase == CallPhase.active;

  CallUiState copyWith({
    CallPhase? phase,
    String? callId,
    String? chatId,
    String? peerId,
    String? peerName,
    String? peerAvatar,
    bool? muted,
    bool? speakerOn,
    Duration? duration,
    String? note,
    bool? canFallback,
    bool? canRetry,
    bool? turnUnavailable,
    CallQuality? quality,
    String? micError,
    String? audioWarning,
    bool? closeNow,
  }) {
    return CallUiState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      chatId: chatId ?? this.chatId,
      peerId: peerId ?? this.peerId,
      peerName: peerName ?? this.peerName,
      peerAvatar: peerAvatar ?? this.peerAvatar,
      muted: muted ?? this.muted,
      speakerOn: speakerOn ?? this.speakerOn,
      duration: duration ?? this.duration,
      note: note ?? this.note,
      canFallback: canFallback ?? this.canFallback,
      canRetry: canRetry ?? this.canRetry,
      micError: micError ?? this.micError,
      turnUnavailable: turnUnavailable ?? this.turnUnavailable,
      audioWarning: audioWarning ?? this.audioWarning,
      quality: quality ?? this.quality,
      closeNow: closeNow ?? this.closeNow,
    );
  }
}

/// هل مؤقت الرنين لسه من حقه يكتب «فائتة»؟
///
/// لأ إلا لو إحنا لسه بنرن فعلًا: أول ما المرحلة تسيب `incoming` أو الصف
/// يبقى عليه `answered_at`، المؤقت مبقاش له لازمة. قبل كده كان مؤقت قديم
/// بيفضل شغال ويكتب missed/no_answer فوق مكالمة متصلة.
bool ringTimedOutAsMissed(CallPhase phase, {required bool answered}) =>
    phase == CallPhase.incoming && !answered;

/// آخر لحظة مسموح فيها بالرنين — من الصف نفسه مش من لحظة عرض الشاشة.
///
/// `expires_at` هو المصدر (started_at + ٤٥ ثانية على السيرفر)، والمهلة
/// المحلية احتياطي لو الصف قديم أو العمود ناقص. الفرق مش شكلي: عرض وصل
/// متأخر (بوش اتأخر، أو قراءة بعد انقطاع) لازم يرن الوقت الباقي بس، مش ٤٥
/// ثانية جديدة من لحظة وصوله.
DateTime ringDeadlineFor(
  CallSession call, {
  Duration fallback = CallService.ringTimeout,
}) =>
    call.expiresAt ?? call.startedAt.add(fallback);

/// خلص وقت الرنين؟
bool ringExpired(DateTime deadline, DateTime now) => !now.isBefore(deadline);

// التلات دوال اللي تحت (ringRowStale / fastPollActive / channelDownLong)
// متحققة في التست كـpredicates: كل واحدة بتاخد اللحظة وبتترجع صح/غلط.
// **اللي مش متغطي هو التوصيل**: إن `_pollIncoming` و`_scheduleIncomingPoll`
// و`handleIncoming` بيغذّوهم بـ`clock.now()` — ده محتاج harness بيفتح مكالمة
// حقيقية (Supabase + WebRTC) ولسه مش موجود. فالتست هنا بيحمي القرار، مش
// النداء.

/// أقصى عمر لصف رنين نقبله. الأقدم منه بيبقى صف معلّق مش مكالمة مستنية.
const Duration staleRingLimit = Duration(seconds: 60); // design-lint: ok (مهلة، مش حركة)

/// صف رنين قديم؟ بيقفل بدل ما يفضل معلّق ويبقى «مشغول» للأبد، ومايتعرضش
/// للمستقبل أصلًا لأن صاحبه مش مستني.
bool ringRowStale(
  DateTime startedAt,
  DateTime now, {
  Duration limit = staleRingLimit,
}) =>
    now.difference(startedAt) > limit;

/// لازم إشعار نظام للمكالمة الواردة اللي جت من الريل تايم؟
///
/// العيب اللي الدالة دي بتقفله: مسار الريل تايم كان بيعرض الشاشة اللي جوه
/// التطبيق بس. والتطبيق في الخلفية، الشاشة دي مش حد شايفها — والسؤال على
/// الجدول موقوف في الخلفية (ده مقصود، توفير بطارية)، فالمكالمة كانت بتضيع
/// من غير أي إشعار. إشعار النظام (CallKit) كان بيتعرض من مسار البوش وحده.
///
/// [alreadyShownFor] بيمنع رنتين لنفس المكالمة لو البوش سبق وعرضها.
bool shouldShowSystemRing({
  required bool foreground,
  required String callId,
  String? alreadyShownFor,
}) =>
    !foreground && callId.isNotEmpty && callId != alreadyShownFor;

/// نافذة القراءة السريعة لجدول المكالمات (بعد إعادة اتصال) لسه شغالة؟
bool fastPollActive(DateTime? until, DateTime now) =>
    until != null && now.isBefore(until);

/// القناة واقعة من مدة طويلة؟ بعد المدة دي بنبطل القراءة كل ٤ ثواني
/// ونرجع لقراءة أبطأ لحد ما ترجع.
const Duration channelDownBurst = Duration(seconds: 90); // design-lint: ok (مهلة شبكة، مش حركة)

bool channelDownLong(
  DateTime? downSince,
  DateTime now, {
  Duration burst = channelDownBurst,
}) =>
    downSince != null && now.difference(downSince) >= burst;

/// مؤقت مهلة المكالمة (رنين/اتصال): بينفّذ [expire] بعد [wait] لو
/// [waiting] لسه بتقول إن الانتظار مستمر.
///
/// الفصل ده مقصود: المهلة نفسها بتتحقن (٤٥ ثانية في التطبيق)، والاختبار
/// بيشغّل نفس الدالة بـ٣٠ مللي ويتأكد إن الحارس بيمنع الإنهاء بعد ما
/// الحالة اتغيّرت.
Timer callDeadline(
  Duration wait,
  bool Function() waiting,
  void Function() expire,
) =>
    Timer(wait, () {
      if (waiting()) expire();
    });

/// مدة المكالمة اللي بتتسجل في السجل وتتعرض بعد النهاية.
///
/// الأصل هو `answered_at` من الصف: من لحظة القبول لآخر لحظة — نفس الفترة
/// اللي بيحسبها السيرفر. عدّاد الواجهة ([ticked]) بيبدأ مع اتصال الميديا
/// (متأخر عن القبول بثانية أو اتنين) وبيتجمّد لما التطبيق يروح للخلفية،
/// فكان بيسجل مدة أقصر من الحقيقية. بنستخدمه بس لما الصف مالوش `answered_at`.
Duration callDurationFor({
  required DateTime? answeredAt,
  required DateTime endedAt,
  required Duration ticked,
}) {
  final start = answeredAt;
  if (start == null) return ticked;
  final measured = endedAt.difference(start);
  return measured.isNegative ? Duration.zero : measured;
}

/// تصحيح نهاية المكالمة قبل ما تتكتب: مستقبل ما ردّش عليها مالهاش «انتهت».
///
/// الصف اللي بيتقفل من مسار تاني (كنس السيرفر، شاشة النظام، إعادة محاولة)
/// كان بيوصل لسجل المستقبل كـ«مكالمة واردة» بمدة، وهو ما ردّش عليها أصلًا،
/// ومش بيدخل فلتر «الفائتة». [answered] من الصف (`answered_at`) مش من
/// الحالة المحلية.
String endStatusForSide({
  required String status,
  required bool answered,
  required bool iAmCallee,
  required CallPhase phase,
}) {
  if (!iAmCallee || answered) return status;
  return status == 'ended' && phase == CallPhase.incoming ? 'missed' : status;
}

/// الحالة اللي بتتكتب في الجدول لما المكالمة تنتهي.
///
/// «مرفوضة» للحالة الوحيدة الصح: رفض قبل القبول. أي إنهاء بعد ما الصف بقى
/// عليه `answered_at` هو «انتهت»، حتى لو الحالة المحلية عند اللي بينهي
/// لسه مش `active`.
String endStatusFor(CallPhase phase, {required bool answered}) {
  if (answered) return 'ended';
  return switch (phase) {
    CallPhase.outgoing => 'missed',
    CallPhase.incoming => 'declined',
    _ => 'ended',
  };
}

/// الحالة اللي بتتكتب لما إشارة `bye` توصل من الطرف التاني.
///
/// المتصل قفل قبل ما أرد: دي «مكالمة فائتة» عندي، مش «انتهت المكالمة».
/// قبل كده الإشارة كانت بتكتب ended، فالسجل والشاشة يقولوا إن مكالمة
/// فاتت كانت مكالمة انتهت، ومن غير زرار «جرّب تاني» اللي بيظهر للفائتة.
String endStatusForBye(CallPhase phase, {required bool answered}) {
  if (answered) return 'ended';
  return phase == CallPhase.incoming ? 'missed' : 'ended';
}

/// هل الإشارة اللي وصلت على البث تخص المكالمة دي؟
///
/// الفلترة بتتطبق جوه كل اشتراك لوحده: شاشة المحادثة وخدمة المكالمة ممكن
/// يكونوا مشتركين على نفس الـtopic `chat:<id>` في نفس اللحظة، والاتنين
/// بيوصلهم نفس البث — فمفيش اشتراك «بيسرق» الحدث من التاني، وكل واحد
/// بيفلتر اللي يخصه.
bool isSignalForCall({
  required Map<String, dynamic> payload,
  required String? callId,
  required String? myUid,
}) {
  if (callId == null || callId.isEmpty) return false;
  if (payload['call_id'] != callId) return false;
  // إشارتنا نفسها بترجع لينا على نفس القناة: مفيش داعي نطبّقها تاني.
  return payload['from_user'] != myUid;
}

/// كل قد إيه بنقرا صف المكالمة من الجدول في المرحلة دي.
///
/// الرنين و«بيتوصل» محتاجين قراءة سريعة: البث ممكن يضيع، والقراءة دي هي
/// اللي بتحدد وقت الاتصال. بعد ما المكالمة تبقى جارية الحالة بتتغير
/// نادرًا (إنهاء الطرف التاني) والبث بيغطيها، فقراءة كل ٥ ثواني كفاية —
/// قبل كده كنا بنقرا كل ١٫٥ ثانية طول المكالمة (حوالي ٢٤٠٠ طلب في الساعة
/// على مكالمة نص ساعة).
Duration statusPollInterval(CallPhase phase) => switch (phase) {
      CallPhase.active => const Duration(seconds: 5), // design-lint: ok (مهلة شبكة، مش حركة)
      _ => const Duration(milliseconds: 1500), // design-lint: ok (توقيت شبكة/إشارات، مش حركة واجهة)
    };

/// مرشحين محليين فشلت كتابتهم (الشبكة قطعت لحظة) بيرجعوا للدور بدل ما
/// يضيعوا: من غير مرشح واحد الاتصال ممكن ما يتمش خالص. [max] بيمنع
/// القايمة إنها تكبر بلا نهاية لو الشبكة واقعة، وبنحتفظ بالأحدث.
List<Map<String, dynamic>> mergeUnsentCandidates({
  required List<Map<String, dynamic>> pending,
  required List<Map<String, dynamic>> unsent,
  int max = 60,
}) {
  if (unsent.isEmpty) return pending;
  final merged = <Map<String, dynamic>>[...unsent, ...pending];
  if (merged.length <= max) return merged;
  return merged.sublist(merged.length - max);
}

/// الصفوف اللي لسه محتاجة تتطبق من قايمة إشارات اتقرت من الجدول.
List<CallSignalRow> pendingSignals({
  required List<CallSignalRow> rows,
  required int afterId,
  required Set<int> applied,
}) =>
    rows
        .where((row) => row.id > afterId && !applied.contains(row.id))
        .toList(growable: false);

/// هل الإشارة دي محتاجة تتطبق؟ إشارتنا إحنا بتتحسب في المؤشر بس (عشان
/// القراءة ما تفضلش ترجعها كل مرة)، مش بتتطبق علينا.
bool signalNeedsApply(CallSignalRow row, String? myUid) =>
    myUid == null || row.fromUser != myUid;

/// صف المكالمة الحالية لسه شغال فعلًا؟ (ولا مكالمة عالقة خلصت من زمان)
///
/// مقفول أو رنينه خلص وقته = مفيش مكالمة، مهما كانت الحالة المحلية بتقول.
bool callRowStillAlive(CallSession? row, {required DateTime now}) {
  if (row == null) return false;
  if (row.isClosed) return false;
  if (row.status == CallStatus.ringing &&
      ringExpired(ringDeadlineFor(row), now)) {
    return false;
  }
  return true;
}

/// إشارة ليها معنى قبل ما يبقى فيه peer connection.
///
/// `ringing` (ACK الرنين) بتغيّر نص المتصل من «جاري الاتصال…» لـ«بيرن…»،
/// و`bye` بتنهي المكالمة — الاتنين مالهمش علاقة بالميديا. أي إشارة تانية
/// (offer/answer/ice) مالهاش معنى من غير اتصال، ولازم تتساب في الجدول.
bool signalAppliesWithoutPeer(CallSignalRow row) =>
    row.kind == 'ringing' || row.kind == 'bye';

/// بيطبّق الإشارات بالترتيب وبيوقف عند أول واحدة فشلت، وبيرجّع المؤشر الجديد.
///
/// المؤشر ما بيتقدمش على إشارة ما اتطبقتش. قبل كده كان بيتقدم قبل التطبيق،
/// فإشارة واحدة فشلت (شبكة وقعت لحظة، أو `setRemoteDescription` رفض الـSDP)
/// كانت بتتخطّى هي وكل اللي بعدها: الـoffer أو الـanswer يضيعوا والمكالمة تفضل
/// «بيتوصل…» لحد ما المهلة تقفلها، ولو كان اللي ضاع `bye` الشاشة تفضل مفتوحة.
Future<int> applySignalsInOrder({
  required List<CallSignalRow> rows,
  required int cursor,
  required String? myUid,
  required Set<int> applied,
  required Future<void> Function(CallSignalRow row) apply,
  void Function(Object error, StackTrace stack)? onError,
}) async {
  var next = cursor;
  for (final row in pendingSignals(
    rows: rows,
    afterId: next,
    applied: applied,
  )) {
    if (signalNeedsApply(row, myUid)) {
      try {
        await apply(row);
      } catch (error, stack) {
        onError?.call(error, stack);
        // الترتيب هو اللي بيمنع offer/answer/ICE إنهم يتلخبطوا: بنقف هنا،
        // والمحاولة الجاية بتقرا من نفس المكان.
        break;
      }
    }
    applied.remove(row.id);
    next = row.id;
  }
  // أي إشارة تحت المؤشر مش هتتقرا تاني، فمفيش لزوم نحتفظ بيها في القايمة.
  applied.removeWhere((id) => id <= next);
  return next;
}

/// إعداد الميديا (مايك/اتصال) لسه شغال على مكالمة قفلت أو اتغيّرت: لازم
/// يتقفل اللي اتفتح في السكوت.
///
/// العيب اللي بيقفله: الإعداد بيستنى getUserMedia و`createPeerConnection`،
/// والمستخدم ممكن يقفل المكالمة في النص. `_releasePeer` بيقفل اللي موجود
/// وقتها بس، وبعدها الإعداد بيكمّل ويكتب `_pc`/`_localStream` من جديد على
/// مكالمة خلصت — اتصال ومايك بيفضلوا شغالين من غير أي مرجع يوصّلهم.
bool setupAbandoned({
  required CallPhase phase,
  required String? setupCallId,
  required String? currentCallId,
}) {
  if (phase == CallPhase.ended || phase == CallPhase.idle) return true;
  return setupCallId != currentCallId;
}

/// هل نبعت offer جديد بعد `iceRestart`؟
///
/// `restartIce` بيولّد مرشحين وبيعلّم إن فيه تفاوض لازم، لكن من غير offer
/// جديد محدش بياخد المرشحين دول: الاتصال ما بيرجعش أبدًا والمكالمة تفضل
/// «بيحاول يوصل تاني…» لحد ما تقفل. المتصل بس اللي يبعت — لو الاتنين بعتوا
/// في نفس اللحظة بيبقى glare والـSDP بيتلخبط.
bool shouldSendIceRestartOffer({
  required bool isCaller,
  required bool callOpen,
}) =>
    isCaller && callOpen;

/// حالة تراك المايك المطلوبة من الكتم.
///
/// بتتطبق على أي ستريم جديد: «جرّب المايك تاني» بيجيب تراك جديد، والكتم كان
/// بيضيع معاه — الزرار لسه «مكتوم» والمايك شغال فعلًا.
bool audioTrackEnabledFor({required bool muted}) => !muted;

/// مين بيتقفل دلوقتي.
///
/// الإنهاء بقى بيشتغل في الخلفية (الشاشة بتقفل من أول ضغطة) والطلب بيكمّل
/// لحد ١٦ ثانية. مكالمة جديدة ممكن تبدأ في الفترة دي، وكان فيه علم واحد
/// لكل المكالمات: `hangUp` على المكالمة الجديدة كان يشوف الإنهاء القديم
/// ويرجّع من غير ما يقفلها — الصف يفضل مفتوح على السيرفر، والشاشة «منتهية»،
/// والاتصال والمايك شغالين. المفتاح هنا رقم المكالمة، فكل مكالمة بتتقفل
/// لوحدها.
class CallEndGuard {
  String? _active;

  /// بيبدأ إنهاء للمفتاح ده. بيرجّع false لو نفس المكالمة بتتقفل خلاص.
  bool begin(String key) {
    if (_active == key) return false;
    _active = key;
    return true;
  }

  bool isEnding(String key) => _active == key;

  /// بيخلّي المفتاح ده بس: إنهاء مكالمة قديمة ما يمسحش إنهاء مكالمة شغالة.
  void release(String key) {
    if (_active == key) _active = null;
  }

  void clear() => _active = null;
}

/// محرك المكالمة الصوتية الفردية (1:1).
///
/// الإشارات (offer / answer / ICE) بتتكتب في جدول `call_signals`، وتريجر على
/// السيرفر بيبعت إشعار صغير على قناة المحادثة `chat:<id>` وقناة كل طرف
/// `user:<uid>` — البث من العميل نفسه محجوب عندنا. العميل بيقرأ الإشارة من
/// الجدول بالرقم اللي وصله، فالترتيب مضمون و RLS بتتحقق على كل قراءة.
class CallService {
  CallService._();

  static final CallService instance = CallService._();

  /// قائمة الاحتياطي: بتستخدم لو نداء ice-servers فشل (شبكة/صلاحية/دالة
  /// مش منشورة).
  ///
  /// STUN عام بس. قبل كده كان فيها TURN مجاني من Metered (openrelay) ببيانات
  /// دخول ثابتة للكل، واتقاس في `tools/relay_probe/README.md` (٢١ ديسمبر
  /// ٢٠٢٦) إنه **مابيرجّعش ولا مرشّح relay** أصلًا (timeout مرتين، على TCP
  /// وعلى TLS). وجوده كان بيخلي التطبيق يفتكر إن عنده سيرفر وسيط، وبيخلي
  /// بيانات الموبايل تبدأ relay إجباري، فالنتيجة مكالمة فاشلة من غير أي تحذير
  /// للمستخدم. STUN لوحده أصدق: المكالمة بتحاول اتصال مباشر والمستخدم بيتقال
  /// له إن الشبكة دي ممكن تمنعها.
  static const List<Map<String, dynamic>> iceServers = <Map<String, dynamic>>[
    <String, dynamic>{'urls': 'stun:stun.l.google.com:19302'},
    <String, dynamic>{'urls': 'stun:stun1.l.google.com:19302'},
    <String, dynamic>{'urls': 'stun:stun.cloudflare.com:3478'},
  ];

  /// كوتة TURN المجانية: ٥٠٠ ميجا في الشهر. العدّاد بيتصفّر مع أول مكالمة
  /// في شهر جديد، ولما الكوتة تخلص بنفضل نستخدم السيرفر الوسيط لما المباشر
  /// ما يتصلش. مكالمة بتاكل من الكوتة أحسن من مكالمة مش شغالة خالص.
  static const int turnBudgetBytes = 500 * 1024 * 1024;

  static const String _turnBytesKey = 'call_turn_bytes_total';
  static const String _turnMonthKey = 'call_turn_bytes_month';

  /// بت ريت Opus الافتراضي (أعلى من 24k لجودة أحسن)، وبيتخفض تلقائيًا لو
  /// الشبكة تعبت بدل ما المكالمة تقطع.
  static int _opusBitrate = 32000;
  static const int _opusBitrateLow = 16000;
  static const int _opusBitrateHigh = 32000;

  /// مدة الرنين قبل ما نعتبرها "مفيش رد".
  static const Duration ringTimeout = Duration(seconds: 45); // design-lint: ok (مهلة شبكة، مش حركة)

  /// لو الاتصال ما اتظبطش في المدة دي بعد القبول.
  static const Duration connectTimeout = Duration(seconds: 10); // design-lint: ok (مهلة شبكة، مش حركة)

  /// مدة المحاولة المباشرة قبل ما نضيف TURN على نفس الاتصال. اتصال مباشر
  /// بيتم في أقل من ثانية على نفس الشبكة، فاللي ما تمش في ٣ ثواني محتاج
  /// سيرفر وسيط على الأغلب. قبل كده كنا بنستنى الـconnectTimeout كامل
  /// والمستخدم كان ممكن يستنى ٢٠ ثانية قبل ما يعرف إن المكالمة فشلت.
  static const Duration turnEscalationDelay = Duration(seconds: 3); // design-lint: ok (مهلة شبكة، مش حركة)

  /// الساعة اللي نوافذ الوقت بتتحسب عليها.
  @visibleForTesting
  Clock clock = const SystemClock();

  /// مدة الرنين الفعلية (٤٥ ثانية في التطبيق).
  ///
  /// مش `const` مباشرة عشان الاختبار يقصّرها: رنين ٤٥ ثانية حقيقية مستحيل
  /// يتغطّى، فمكالمة بتفضل ترن للأبد مش هي اللي هتكشفها تست.
  Duration ringWait = ringTimeout;

  /// مدة انتظار الاتصال الفعلية (١٠ ثواني في التطبيق).
  Duration connectWait = connectTimeout;

  /// للاختبارات: ساعة بديلة ومهل قصيرة.
  @visibleForTesting
  void useTimingsForTest({Clock? clock, Duration? ring, Duration? connect}) {
    if (clock != null) this.clock = clock;
    if (ring != null) ringWait = ring;
    if (connect != null) connectWait = connect;
  }

  final CallRepository _repo = CallRepository();
  final StreamController<CallUiState> _states =
      StreamController<CallUiState>.broadcast();

  Stream<CallUiState> get states => _states.stream;

  /// رسايل قصيرة للمستخدم بعد ما الشاشة تقفل.
  ///
  /// الإلغاء بينفّذ على طول والطلب بيكمل في الخلفية، فلو الطلب فشل مفيش
  /// شاشة نعرض فيها السبب: التنبيه العام هو المكان الوحيد.
  final StreamController<String> _notices =
      StreamController<String>.broadcast();

  Stream<String> get notices => _notices.stream;

  /// هل فيه تراك صوت جاهز؟ الكتم من غيره مالوش معنى.
  bool get hasAudioTrack =>
      _localStream?.getAudioTracks().isNotEmpty ?? false;

  /// نغمة DTMF للباد اللي جوّه المكالمة. بترجّع false لو مفيش تراك.
  bool sendDtmf(String tone) {
    final pc = _pc;
    final tracks = _localStream?.getAudioTracks() ?? const <MediaStreamTrack>[];
    if (pc == null || tracks.isEmpty) return false;
    try {
      _dtmf ??= pc.createDtmfSender(tracks.first);
      _dtmf!.insertDTMF(tone);
      return true;
    } catch (error) {
      debugPrint('[call] dtmf $error');
      return false;
    }
  }

  void _notify(String message) {
    if (!_notices.isClosed) _notices.add(message);
  }

  CallUiState _state = const CallUiState(phase: CallPhase.idle);
  CallUiState get state => _state;

  /// للاختبار: بنحط الشاشة في حالة مكالمة معينة من غير شبكة ولا تسجيل
  /// دخول، عشان نختبر أزرار المكالمة الحقيقية مش نسخة منها.
  @visibleForTesting
  void debugSetState(CallUiState next) {
    _state = next;
    _states.add(next);
  }

  /// خطّاف اختبار: بيتنادى بعد ما الاتصال والستريمات يتقفلوا في
  /// [_releasePeer]، عشان التست يثبت إن مسار الإغلاق اتنفّذ من غير بلجن
  /// WebRTC (اللي مش بيتولد في بيئة تست).
  @visibleForTesting
  void Function()? debugOnMediaReleased;

  /// مايك المتصل فشل بعد ما الرنين اتبعت (الجلسة لسه قايمة).
  bool get mediaFailed => _mediaFailed;

  SupabaseClient get _db => Supabase.instance.client;
  String? get _myUid => _db.auth.currentUser?.id;

  /// هل فيه مستخدم مسجل دخول؟ [startCall] بترجع صامتة من غيره، فالواجهة
  /// بتحتاج تسأل قبلها عشان تقول للمستخدم السبب بدل ما الزرار يبان ميت.
  bool get isSignedIn => _myUid != null;

  CallSession? _call;
  RTCPeerConnection? _pc;
  RTCDTMFSender? _dtmf;
  MediaStream? _localStream;
  MediaStream? _remoteStream;

  /// على الويب بس: البلجن مابيشغّلش صوت الطرف التاني لوحده — الصوت بيطلع من
  /// عنصر `<audio>` جوه `RTCVideoRenderer`، والتطبيق مكانش بيعمل واحد خالص.
  /// على الموبايل النظام بيشغّل الصوت بنفسه، فمانعملوش هناك.
  RTCVideoRenderer? _webRemoteAudio;

  /// حراسة الصوت الواصل: المؤقت اللي بيشوف بعد ما الاتصال يتم إذا كان فيه
  /// بايتات داخلة فعلًا، وهل اتنفذت مرة واحدة في المكالمة دي.
  Timer? _audioWatchdogTimer;
  bool _audioWatchdogFired = false;
  int _remoteAudioBytes = 0;
  RealtimeChannel? _chatChannel;
  RealtimeChannel? _userChannel;

  /// اشتراك قناة المستخدم (UserRealtime هو مالكها)، وقراءة الجدول كل كام
  /// ثانية كشبكة أمان. و`_lastRungId` آخر مكالمة رنّت خلاص، عشان ما نرنش
  /// مرتين على نفس المكالمة.
  /// نبضة كل ٢٠ ثانية والمكالمة متصلة، عشان صف المكالمة مايفضلش مفتوح
  /// للأبد لو التاب اتقفل.
  Timer? _heartbeatTimer;
  StreamSubscription<Map<String, dynamic>>? _incomingSub;
  Timer? _incomingTimer;
  Timer? _bootWatchTimer;
  String? _lastRungId;
  bool _foreground = true;

  /// آخر مكالمة عملنا لها إشعار نظام من مسار الريل تايم (منع التكرار).
  String? _systemRungId;

  /// قبول/رفض جاي من شاشة النظام قبل ما الجلسة تكون جاهزة (التطبيق كان
  /// مقفول). بيتنفّذ أول ما الاشتراك يبدأ، وإلا القبول بيضيع والمتصل يفضل
  /// بيرن لحد ما الرنين يخلص.
  String? _pendingCallKitAccept;
  String? _pendingCallKitDecline;

  /// لحد امتى بنقرا جدول المكالمات بسرعة بعد إعادة اتصال.
  DateTime? _fastPollUntil;

  /// أول لحظة شفنا فيها قناة الـrealtime وهي واقعة (بتتصفّر أول ما ترجع).
  /// بتحكم الفولباك: ٤ ثواني في أول ٩٠ ثانية، وبعدها ١٥.
  DateTime? _channelDownSince;
  StreamSubscription<String>? _reconnectSub;

  /// كل معالجة إشارة بتتصف ورا اللي قبلها: الترتيب هو اللي بيمنع
  /// offer/answer/ICE إنهم يتلخبطوا.
  Future<void> _chain = Future<void>.value();
  int _lastSignalId = 0;

  /// إشارات اتطبقت من البث نفسه (بقت شايلة الـpayload من patch_089) عشان
  /// القراءة من الجدول ما تطبقهاش تاني.
  final Set<int> _appliedSignalIds = <int>{};
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = <RTCIceCandidate>[];

  /// آخر iceServers جت من الدالة، ووقت الجلب والـttl بتاعها.
  List<Map<String, dynamic>> _ice = iceServers;
  DateTime? _iceFetchedAt;
  int _iceTtlSeconds = 0;

  /// STUN بس (المحاولة الأولى) وTURN (لما المباشر يفشل).
  List<Map<String, dynamic>> _stunServers = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _turnServers = const <Map<String, dynamic>>[];
  bool _usingTurn = false;
  bool _turnUnavailable = false;
  int _turnBytesUsed = 0;
  int _lastRelayBytes = 0;
  Timer? _usageTimer;
  Timer? _turnEscalationTimer;
  int _goodSamples = 0;

  /// مرشحينا المحليين بيتجمعوا شوية وبعدين يتكتبوا في صف واحد بدل ما كل
  /// مرشح يبقى صف إشارة لوحده (المكالمة كانت بتعمل ٣٠-٦٠ صف).
  final List<Map<String, dynamic>> _localCandidates = <Map<String, dynamic>>[];
  Timer? _iceFlush;
  bool _relayInPlay = false;

  /// متابعة صف المكالمة من الجدول. البث تحسين مش ضمان، فمن غيره المتصل
  /// بيفضل «بيرن…» بعد ما الطرف التاني يرد أو يقفل.
  Timer? _pollTimer;

  /// نوع الشبكة وإعدادات ICE للمكالمة الحالية (بيانات موبايل = relay إجباري).
  CallIcePolicy _policy =
      const CallIcePolicy(kind: CallNetworkKind.unknown, relayOnly: false);

  /// تشخيص المكالمة الحالية: الأوقات وأرقام الشبكة.
  CallDiagnostics _diag = const CallDiagnostics();

  /// محاولات إعادة ICE بعد فشل الاتصال، وسقفها.
  int _iceRetries = 0;
  static const int _maxIceRetries = 1;

  /// عدادات للتشخيص: مرشحات relay المحلية، مرشحات الطرف التاني، ومصدر
  /// سيرفرات الوسيط (الدالة ولا الاحتياطي المكتوب في الكود).
  int _localRelayCandidates = 0;
  int _remoteCandidates = 0;

  /// الرنين اتبعت والمستقبل بيرن، بس مايك المتصل فشل: الجلسة بتفضل قايمة
  /// والمتصل يقدر يجرّب المايك تاني أو يلغي.
  bool _mediaFailed = false;

  /// جهاز المستلم بعت ACK إنه بدأ يرن فعلًا (إشارة `ringing`).
  ///
  /// من غيره المتصل مايقولش «بيرن…» خالص: كتابة صف المكالمة وإرسال الـoffer
  /// مش معناهم إن حد رن على الجهاز التاني.
  bool _ringAcked = false;

  /// المكالمة اللي بعتنا لها ACK الرنين، عشان ما نبعتهوش مرتين.
  String? _ringAckSentFor;

  /// مستنيين قرار المستخدم في المايك (مفيش peer connection لسه). مؤقت
  /// الاتصال مابيشتغلش في الحالة دي، وإلا كان بيقفل المكالمة قبل ما يختار.
  bool _awaitingMediaChoice = false;

  /// سقف انتظار قرار المايك. لو المستخدم مااختارش، بنكمّل «سماع بس» بدل ما
  /// المكالمة تفضل مفتوحة من غير مؤقت اتصال ولا مؤقت إنهاء.
  Timer? _mediaChoiceTimer;

  /// قراءات متتالية رجعت «الصف مش موجود». مكالمة صفها اختفى من السيرفر
  /// مالهاش نهاية تانية، فبعد ٣ قراءات بنقفلها محليًا.
  int _missingPolls = 0;

  Timer? _ringTimer;
  Timer? _connectTimer;
  Timer? _durationTimer;
  Timer? _dropTimer;

  /// مين بيتقفل دلوقتي (رقم المكالمة).
  final CallEndGuard _endGuard = CallEndGuard();

  /// مفتاح المكالمة الحالية في [_endGuard].
  String get _endKey => _call?.id ?? '';

  /// المستخدم دوس «قبول» والقبول بيتسجل. ممنوع أي رفض/انشغال/مؤقت يكتب
  /// declined في الفترة دي.
  bool _accepting = false;

  // ---------------------------------------------------------------
  // الاشتراك الدائم على قناة المستخدم: منه بنعرف إن حد بيتصل بينا حتى لو
  // التطبيق مفتوح على شاشة تانية.
  // ---------------------------------------------------------------
  Future<void> listenForIncoming() async {
    final me = _myUid;
    if (me == null) return;
    if (_incomingSub != null) return;
    // قناة `user:<uid>` ملك UserRealtime لوحده (اشتراك واحد للقناة كلها).
    // قبل كده كنا بنفتح اشتراك تاني على نفس الـtopic من هنا، والسيرفر
    // بيبعت الحدث لاشتراك واحد بس: الاشتراك التاني بيفضل من غير أحداث
    // خالص، والمكالمة الواردة مكانتش توصل للمستقبل أبدًا.
    _incomingSub = UserRealtime.instance.calls.listen(_onUserCallEvent);
    // كاش الأسماء يتقرا قبل أول مكالمة واردة: لو اتقرا بعد كده، أول مكالمة
    // بتدفع نفس الثمن (~٥٠٠ مللي) اللي الكاش موجود عشان يمنعه.
    unawaited(PeerNameCache.instance.load());
    _startIncomingWatchAfterBoot();
    // التطبيق كان مقفول ومكالمة رنّت وخلصت: شاشة النظام بتبقى فاضلة معلّقة.
    unawaited(reconcileCallkitScreens());
    // قرار من شاشة النظام وصل قبل الجلسة: بننفّذه دلوقتي.
    final accept = _pendingCallKitAccept;
    final decline = _pendingCallKitDecline;
    _pendingCallKitAccept = null;
    _pendingCallKitDecline = null;
    if (decline != null) unawaited(declineFromCallKit(decline));
    if (accept != null) unawaited(acceptFromCallKit(accept));
  }

  /// حدث `call_changed` من قناة المستخدم.
  void _onUserCallEvent(Map<String, dynamic> map) {
    final me = _myUid;
    if (me == null) return;
    final callId = map['call_id'] as String?;
    final status = callStatusFrom(map['status'] as String?);
    // مكالمة شغالة عندي وحالتها اتغيرت عند الطرف التاني: المسار ده احتياطي
    // لـchat:<id> لو القناة دي وقعت أو اتأخرت.
    if (callId != null && callId == _call?.id && status != CallStatus.ringing) {
      _enqueue(() => _onRemoteStatus(status));
      return;
    }
    if ((map['callee_id'] as String?) != me) return;
    if (status != CallStatus.ringing) return;
    if (callId == null) return;
    if (callId == _lastRungId) return;
    _lastRungId = callId;
    unawaited(_onIncomingBroadcast(callId, map['chat_id'] as String?));
  }

  /// شبكة أمان: قراءة جدول المكالمات في المقدمة بس.
  ///
  /// البث هو المسار الأساسي، والقراءة دي احتياطي لما البث يضيع. قبل كده
  /// كانت كل ٤ ثواني على طول — يعني ~٩٠٠ طلب في الساعة لكل مستخدم فاتح
  /// التطبيق، حتى والاتصال سليم. دلوقتي:
  /// - قناة المستخدم مشتركة وثابتة: قراءة كل ٣٠ ثانية (احتياطي رخيص).
  /// - القناة واقعة أو لسه بتشترك، أو لسه راجعة من انقطاع: كل ٤ ثواني.
  /// أول قراءة دايمًا فورية، وكل إعادة اتصال بتسرّع القراءة ٢٠ ثانية
  /// لحد ما الاشتراك يتأكد — فلو البث ضاع والمكالمة لسه بترن، الاحتياطي
  /// بيلقطها في نفس النافذة القديمة.
  /// أول قراءة لجدول المكالمات بعد الإقلاع، مش في نصه.
  ///
  /// البث على قناة المستخدم هو المسار الأساسي للمكالمة الواردة، والقراءة
  /// دي شبكة أمان للرنين اللي بدأ قبل ما التطبيق يفتح. كانت بتتبعت في نفس
  /// لحظة طلب القايمة: في قياس بناء ٣٠٣ على الويب كانت آخر طلب في الإقلاع
  /// وخلص عند ٦٢٠٨ مللي — يعني ~٣ ثواني بعد ما القايمة ظهرت — وبنتاخد
  /// الشبكة من اللي الشاشة مستنياه. تأجيلها ٦٠٠ مللي بيحوّلها لشغل خلفية:
  /// أول إطار في القياس بيحصل ~١٫٣ ثانية، واللقطة بتوصل ~١٫٧، فالـ٦٠٠ بعد
  /// أول إطار بتخليها بعد اللقطة ومش في نفس موجتها.
  ///
  /// الثمن: رنين بدأ قبل الفتح بيظهر متأخر ١٫٥ ثانية. البث المباشر
  /// (المكالمة اللي بتيجي والتطبيق فاتح) مش متأثر خالص.
  void _startIncomingWatchAfterBoot() {
    _bootWatchTimer?.cancel();
    _bootWatchTimer = Timer(const Duration(milliseconds: 600), () { // design-lint: ok (مهلة شبكة، مش حركة)
      _bootWatchTimer = null;
      _startIncomingWatch();
    });
  }

  void _startIncomingWatch() {
    _incomingTimer?.cancel();
    if (!_foreground) return;
    _fastPollUntil = null;
    _reconnectSub ??= UserRealtime.instance.reconnected.listen((_) {
      _fastPollUntil = clock.now().add(const Duration(seconds: 20));  // design-lint: ok (مهلة شبكة، مش حركة)
      _scheduleIncomingPoll(immediate: true);
    });
    _scheduleIncomingPoll(immediate: true);
  }

  void _scheduleIncomingPoll({bool immediate = false}) {
    _incomingTimer?.cancel();
    // `pageHidden` بيسأل المتصفح نفسه على الويب: `AppLifecycleState` لوحده
    // مكانش بيمنع السؤال والتاب في الخلفية (اتقاس ١٥ طلب على
    // `call_sessions` في ٦٢ ثانية).
    if (!_foreground || pageHidden) return;
    // جلسة ميتة: مفيش فايدة نسأل `call_sessions` بتوكن مرفوض — كان
    // بيسأل كل ٤ ثواني وكل مرة 401. الاستئناف بيبقى بعد الدخول من جديد.
    if (SessionExpiry.isDead) return;
    // القراءة البطيئة (٣٠ ثانية) متقفولة افتراضيًا لحد ما اختبار
    // «المكالمة بترن بعد قطع الشبكة» يعدّي على المحاكي. تفويت مكالمة
    // واردة أسوأ عطل في التطبيق، فالتغيير ده ما ينزلش قبل إثبات.
    // تفعيله: --dart-define=SLOW_CALL_POLL=true
    // الافتراضي اتقلب: طالما قناة الـrealtime واصلة، مفيش داعي نسأل الجدول
    // كل ٤ ثواني — ده poll دائم على شبكة موبايل من غير فايدة ٩٩٪ من الوقت.
    // للرجوع للسلوك القديم: --dart-define=SLOW_CALL_POLL=false
    const slowWhenHealthy =
        bool.fromEnvironment('SLOW_CALL_POLL', defaultValue: true);
    final bool connected = UserRealtime.instance.isConnected;
    // أول لحظة شفنا فيها القناة واقعة. بتتصفّر أول ما ترجع.
    if (connected) {
      _channelDownSince = null;
    } else {
      _channelDownSince ??= clock.now();
    }
    final DateTime? downSince = _channelDownSince;
    // قناة واقعة: ٤ ثواني في أول ٩٠ ثانية (بنمسك مكالمة جاية بسرعة)، وبعدها
    // ١٥ ثانية لحد ما ترجع. poll كل ٤ ثواني لوقت غير محدود على شبكة بايظة
    // هو أسوأ استهلاك في أسوأ وقت.
    final bool downLong = channelDownLong(downSince, clock.now());
    final bool burst = fastPollActive(_fastPollUntil, clock.now());
    // «مش متصل» عند الإقلاع مش معناه «القناة واقعة»: الاشتراك لسه في
    // السكة. قبل التفرقة دي كانت أول قراءة (عند ~٢ ثانية) بتلاقي القناة
    // لسه ما اشتركتش، فبتسلّح poll كل ٤ ثواني — وده اللي كان بيطلّع
    // `call_sessions` تاني عند ٥٫٥–٦ ثواني في قياس ٣٠٨.
    final bool neverConnected = !connected && !UserRealtime.instance.everConnected;
    final bool fast = neverConnected
        ? false
        : (!connected ? !downLong : (!slowWhenHealthy || burst));
    // ومكالمة مفتوحة أصلًا: فيه مؤقت تاني بيقرا نفس الصف كل ١٫٥ ثانية
    // لمتابعة المكالمة نفسها، فالقراءة دي بقت مكرّرة. ١٥ ثانية كفاية
    // لالتقاط مكالمة تانية جاية، وتوفر تلات أرباع الطلبات طول المكالمة.
    final bool inCall = _state.phase != CallPhase.idle &&
        _state.phase != CallPhase.ended;
    final delay = immediate
        ? Duration.zero
        : inCall
            ? const Duration(seconds: 10) // design-lint: ok (مهلة شبكة، مش حركة)
            : fast
                ? const Duration(seconds: 4) // design-lint: ok (مهلة شبكة، مش حركة)
                : Duration(seconds: connected ? 45 : 15); // design-lint: ok (مهلة شبكة، مش حركة)
    _incomingTimer = Timer(delay, () {
      unawaited(_pollIncoming());
      _scheduleIncomingPoll();
    });
  }

  /// التطبيق في المقدمة ولا في الخلفية. في الخلفية بنوقف قراءة الجدول
  /// (الإشعار بيمسك المكالمة هناك)، وفي المقدمة بنرجع نقراه.
  void setForeground(bool foreground) {
    if (_foreground == foreground) return;
    _foreground = foreground;
    if (!foreground) {
      _incomingTimer?.cancel();
      _incomingTimer = null;
      // سؤال حالة المكالمة كمان: اتقاس ٢١ طلب في ٦٧ ثانية (كل ٤ ثواني)
      // على `call_sessions` والتطبيق في الخلفية. مفيش حد شايف الشاشة،
      // والإشارات اللي بتوصل متأخرة بتتلم عند الرجوع بطلب واحد.
      // من غير السطرين دول البطارية والداتا والسيرفر بيدفعوا التمن.
      _pollTimer?.cancel();
      _pollTimer = null;
      return;
    }
    if (pageHidden) return;
    if (_incomingSub != null) _startIncomingWatch();
    // رجع للمقدمة ومكالمة لسه مفتوحة: الدورة ترجع، ومعاها قراءة واحدة
    // فورًا عشان الحالة اللي اتغيرت وهو بره تبان في نفس اللحظة بدل ما
    // تستنى أول دورة.
    final CallSession? current = _call;
    if (current != null &&
        _state.phase != CallPhase.ended &&
        _state.phase != CallPhase.idle) {
      if (_state.phase == CallPhase.incoming &&
          ringExpired(ringDeadlineFor(current), clock.now())) {
        // رجع والتطبيق كان بره والرنين خلص: الشاشة تقفل «فائتة» فورًا بدل
        // ما تستنى أول قراءة من الجدول.
        unawaited(_finish(
          status: 'missed',
          note: 'مكالمة فائتة',
          reason: 'no_answer',
        ));
      } else {
        _startStatusPolling(statusPollInterval(_state.phase));
        unawaited(_pollCall());
      }
    }
    // شاشات مكالمات النظام اللي فاضلة من مكالمات خلصت (التطبيق كان مقفول
    // وقت الرنين): بتتقفل هنا.
    unawaited(reconcileCallkitScreens());
  }

  /// قراءة جدول الرنين شغالة دلوقتي؟ على شبكة بطيئة الاستعلام بياخد
  /// أكتر من ٤ ثواني، فالمؤقت كان بيبدأ قراءة جديدة فوق اللي لسه ما ردّش
  /// (نفس الاستعلام مرتين). واحدة في الطريق كفاية.
  bool _pollingIncoming = false;

  /// قراءة حالة المكالمة شغالة دلوقتي؟ نفس سبب [_pollingIncoming]: على
  /// شبكة بطيئة القراءة بتاخد أكتر من دورة المؤقت (١٫٥ث في الرنين)، فكل
  /// دورة كانت بتفتح قراءة جديدة فوق اللي لسه ما ردّتش. والأخطر إن كل
  /// قراءة بترجع بتنادي [_onRemoteStatus]، فحالتين بيتنفذوا مع بعض على
  /// نفس ماكينة الحالة (قبول/إنهاء مكرر).
  bool _pollCallInFlight = false;

  /// مكالمة جاية من الجدول: نفس مسار البث بالظبط، بس من غير ما نعتمد عليه.
  Future<void> _pollIncoming() async {
    if (_pollingIncoming) return;
    // نفس الحماية عند التنفيذ: ممكن التاب يتخفي والمؤقت كان اتسلّح قبله.
    if (pageHidden) return;
    final me = _myUid;
    if (me == null) return;
    _pollingIncoming = true;
    try {
      final call = await _repo.incomingRinging();
      if (call == null || call.calleeId != me) return;
      if (call.id == _lastRungId) return;
      if (call.isExpired || ringRowStale(call.startedAt, clock.now())) {
        // صف رنين قديم: بنقفله بدل ما يفضل معلّق ويبقى «مشغول» للأبد.
        // الفحص ده قبل «مشغول» عن قصد: صف فات وقته «محدش رد»، مش «مشغول».
        await _repo.closeStaleCalls();
        return;
      }
      // في مكالمة شغالة: بنرفض الجديدة ونقول للمتصل «مشغول» بدل ما نسكت
      // وهو يفضل يرن ٤٥ ثانية. الفحص بعد قراءة الصف لأن الرفض محتاج رقمه.
      if (await _busyWithLiveCall()) {
        await _declineAsBusy(call.id);
        return;
      }
      _lastRungId = call.id;
      await handleIncoming(call);
    } catch (error) {
      debugPrint('[call] $error');
      // الشبكة وقعت لحظة: المحاولة الجاية بعد ٤ ثواني
    } finally {
      _pollingIncoming = false;
    }
  }

  Future<void> stopListening() async {
    // مكالمة شغالة وقت الخروج من الحساب: المايك والاتصال لازم يتقفلوا.
    //
    // قبل كده الدالة دي كانت بتقفل الاشتراكات بس، والمستخدم اللي بيعمل خروج
    // وهو في مكالمة كان بيسيب المايك مفتوح والاتصال شغال لحد ما العملية
    // تتقفل — والشاشة اتشالت من غير ما حد يقفل حاجة.
    final bool hadCall = _state.phase != CallPhase.idle &&
        _state.phase != CallPhase.ended;
    _cancelCallTimers();
    await _releasePeer();
    if (hadCall) {
      _setState(const CallUiState(phase: CallPhase.ended, note: 'انتهت المكالمة'));
    }
    _call = null;
    _reset();
    _cancelListeningTimers();
    await _incomingSub?.cancel();
    _incomingSub = null;
    await _reconnectSub?.cancel();
    _reconnectSub = null;
    final channel = _userChannel;
    _userChannel = null;
    if (channel != null) {
      try {
        await _db.removeChannel(channel);
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
  }

  /// شاشات/إشعارات مكالمات النظام اللي مالهاش مكالمة لسه بترن: بتتقفل.
  ///
  /// النظام بيرسم شاشة المكالمة الواردة لوحده (CallKit) والتطبيق ممكن يكون
  /// مقفول وقت الرنين، فمحدش بيقفلها لما المكالمة تخلص من الطرف التاني —
  /// المستخدم بيفضل شايف أزرار قبول/رفض لمكالمة انتهت. بنقفل أي شاشة صفّها
  /// مش «ringing» أو خلص وقت رنينها، مع بداية الجلسة ومع كل رجوع للمقدمة.
  Future<void> reconcileCallkitScreens() async {
    if (kIsWeb) return;
    await CallKitService.instance.reconcile((String callId) async {
      if (callId.isEmpty) return true;
      // المكالمة اللي إحنا فيها فعلًا ولسه بترن: شاشتها تفضل.
      if (callId == _call?.id && _state.phase == CallPhase.incoming) return true;
      try {
        final row = await _repo.loadCall(callId);
        if (row == null) return false;
        if (row.status != CallStatus.ringing) return false;
        return !ringExpired(ringDeadlineFor(row), clock.now());
      } catch (error) {
        debugPrint('[call] $error');
        // مقدرناش نتأكد: مانقفلش شاشة مكالمة ممكن تكون شغالة فعلًا.
        return true;
      }
    });
  }

  // ---------------------------------------------------------------
  // مكالمة صادرة
  // ---------------------------------------------------------------
  Future<void> startCall({
    required String chatId,
    required String calleeId,
    required String peerName,
    String? peerAvatar,
  }) async {
    if (_state.isBusy) return;
    final me = _myUid;
    if (me == null) return;
    if (calleeId.isEmpty || calleeId == me) {
      _emit(const CallUiState(
        phase: CallPhase.ended,
        note: 'المكالمات الصوتية للمحادثات الفردية بس',
      ));
      return;
    }

    _reset();
    _diag = CallDiagnostics(startedAt: DateTime.now());
    _setState(CallUiState(
      phase: CallPhase.outgoing,
      chatId: chatId,
      peerId: calleeId,
      peerName: peerName,
      peerAvatar: peerAvatar,
      // «جاري الاتصال» مش «بيرن»: إحنا لسه ما أخدناش إذن المايك ولا كتبنا
      // صف المكالمة، فمفيش حاجة بترن على الجهاز التاني لحد دلوقتي.
      note: 'جاري الاتصال…',
    ));

    try {
      // الرنين الأول: الصف بيتكتب في الجدول قبل أي حاجة، والتريجر بيوصل
      // الإشعار للطرف التاني. قبل كده كنا بنجهّز المايك قبل الصف، فلو
      // مايك المتصل فيه مشكلة مفيش مكالمة تتسجل أصلًا والمستقبل مايعرفش
      // إن حد بيتصل بيه.
      if (peerName.trim().isEmpty) unawaited(_fillPeerName(calleeId));

      // إذن المايك قبل ما الصف يتكتب.
      //
      // قبل كده كان getUserMedia جوه _preparePeer بعد الصف: الطرف التاني
      // يشوف مكالمة جاية والمتصل لسه مستني إذن المايك، والـoffer مبيطلعش
      // لحد ١٢ ثانية. أي إلغاء في النافذة دي كان بيقفل المكالمة قبل ما
      // الـoffer يتولد أصلًا، والمستقبل مايشوفش حاجة.
      final mic = await _acquireMic();
      if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) {
        // المستخدم لغى وهو بيرد على إذن المايك: بنقفل الستريم ومش بنكتب صف.
        for (final track in mic?.getTracks() ?? const <MediaStreamTrack>[]) {
          try {
            track.stop();
          } catch (error) {
      debugPrint('[call] $error');
    }
        }
        try {
          await mic?.dispose();
        } catch (error) {
      debugPrint('[call] $error');
    }
        return;
      }
      _localStream = mic;
      if (mic == null) {
        // مفيش مايك: المكالمة مكمّلة سماع بس، والمستخدم شايف السبب.
        _setState(_state.copyWith(
          micError: 'المايك مقفول — المكالمة هتكون سماع بس',
        ));
      }

      final call = await _repo.startCall(chatId: chatId, calleeId: calleeId);
      _call = call;
      _diag = _diag.copyWith(callId: call.id);
      _setState(_state.copyWith(callId: call.id));
      _startStatusPolling(const Duration(seconds: 1));  // design-lint: ok (مهلة شبكة، مش حركة)
      _ringTimer = callDeadline(
        ringWait,
        () => _state.phase == CallPhase.outgoing,
        () => unawaited(_finish(
          status: 'missed',
          note: 'مفيش رد',
          reason: 'no_answer',
        )),
      );

      await _listenChat(chatId);

      // الميديا: بنستخدم الستريم اللي خدناه فوق، من غير getUserMedia تاني،
      // فالـoffer بيطلع على طول بدل ما يستنى إذن المايك.
      await _preparePeer(
        stream: _localStream,
        allowNoMic: _localStream == null,
        skipMic: true,
      );

      final offer = await _pc!.createOffer();
      final tuned = RTCSessionDescription(_tuneSdp(offer.sdp ?? ''), offer.type);
      await _pc!.setLocalDescription(tuned);
      await _repo.sendSignal(
        callId: call.id,
        kind: 'offer',
        payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
      );
      _diag = _diag.copyWith(offerSentAt: DateTime.now());
    } catch (error, stack) {
      // المستخدم لغى المكالمة قبل ما الميديا تجهز: مفيش حاجة نعملها،
      // وممنوع نطلّع رسالة مايك على مكالمة اتلغت.
      if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) {
        return;
      }
      debugPrint('call start failed: $error');
      _reportCallError(error, stack, 'start');
      // الجلسة اتسجلت خلاص والمستقبل بيرن: ممنوع نقفلها عشان مايك
      // المتصل. بنسيب الرنين شغال، وبنقول للمتصل السبب ويقدر يجرّب تاني
      // أو يلغي (الإلغاء بيسجلها فائتة عند الطرف التاني).
      if (_call != null && !_call!.isClosed) {
        // الرنين ماشي عادي: المايك مش سبب يوقف المكالمة. بنسيب نص الحالة
        // زي ما هو، وبنحط سبب المايك في تحذير منفصل مع خيار «استمر بدون
        // مايك» (سماع بس).
        _mediaFailed = true;
        _setAwaitingMediaChoice(true);
        _setState(_state.copyWith(
          note: _ringNote,
          micError: startErrorMessage(error),
          canFallback: false,
          canRetry: true,
        ));
        return;
      }
      // الحظر مش عطل: السيرفر رفض المكالمة بنص واضح (errcode 42501). بنعرض
      // النص زي ما هو، وبنسيب «جرّب تاني» و«ابعت رسالة صوتية» بره — الاتنين
      // هيترفضوا بنفس السبب.
      final blocked = isBlockedCallError(error);
      if (blocked) _notify(callUnavailableText);
      await _finish(
        status: 'failed',
        note: startErrorMessage(error),
        reason: blocked ? 'blocked' : 'start_failed',
        // سبب الفشل غالبًا المايك: نعرض له الإعدادات وبديل الرسالة الصوتية.
        canFallback: !blocked,
        allowRetry: !blocked,
      );
    }
  }

  /// بيجيب المايك لو مش موجود ويحطه على الاتصال القايم.
  ///
  /// [_preparePeer] بترجع فورًا لو `_pc` موجود، فإعادة المحاولة القديمة كانت
  /// بتعمل offer جديد من غير أي تراك صوت: الزرار بيشتغل والنتيجة صفر.
  Future<void> _attachMicIfMissing() async {
    final current = _localStream;
    if (current != null && current.getAudioTracks().isNotEmpty) return;
    final mic = await _acquireMic();
    if (mic == null) throw StateError('mic_unavailable');
    _localStream = mic;
    final track = mic.getAudioTracks().first;
    // الكتم بيفضل زي ما هو: مينفعش المايك يرجع شغال والزرار مكتوم.
    track.enabled = audioTrackEnabledFor(muted: _state.muted);
    final pc = _pc;
    if (pc != null) {
      RTCRtpSender? audioSender;
      for (final sender in await pc.getSenders()) {
        if (sender.track?.kind == 'audio') {
          audioSender = sender;
          break;
        }
      }
      if (audioSender != null) {
        await audioSender.replaceTrack(track);
      } else {
        await pc.addTrack(track, mic);
      }
    }
  }

  /// إعادة محاولة المايك على نفس المكالمة (الرنين فاضل شغال).
  ///
  /// بتشتغل في حالتين: الميديا فشلت في البداية (`_mediaFailed`)، أو
  /// المكالمة ماشية «سماع بس» وفيها تحذير مايك (`micError`) — الزرار ظاهر
  /// للمستخدم في الحالتين، فلازم يشتغل في الحالتين.
  Future<void> retryMedia() async {
    final call = _call;
    if (call == null || call.isClosed) return;
    if (!_mediaFailed && _state.micError.isEmpty) return;
    _setState(_state.copyWith(
      note: 'بيتوصل…',
      canFallback: false,
      canRetry: false,
    ));
    try {
      await _attachMicIfMissing();
      await _preparePeer();
      _mediaFailed = false;
      _setAwaitingMediaChoice(false);
      final answered = _state.phase == CallPhase.connecting;
      // المايك رجع: التحذير وزرار المحاولة بيتشالوا.
      _setState(_state.copyWith(
        note: answered ? 'بيتوصل…' : _ringNote,
        micError: '',
        canRetry: false,
      ));
      final offer = await _pc!.createOffer();
      final tuned = RTCSessionDescription(_tuneSdp(offer.sdp ?? ''), offer.type);
      await _pc!.setLocalDescription(tuned);
      await _repo.sendSignal(
        callId: call.id,
        kind: 'offer',
        payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
      );
      _diag = _diag.copyWith(offerSentAt: DateTime.now());
      if (answered) _startConnectTimer();
    } catch (error, stack) {
      _reportCallError(error, stack, 'retry_media');
      // المكالمة اتقفلت وإحنا بنجهّز المايك: مفيش زرار نرجّعه لمكالمة خلصت.
      if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) {
        return;
      }
      _mediaFailed = true;
      _setState(_state.copyWith(
        note: _state.phase == CallPhase.connecting ? 'بيتوصل…' : _ringNote,
        micError: startErrorMessage(error),
        canRetry: true,
      ));
    }
  }

  /// نكمل المكالمة من غير مايك: بنسمع الطرف التاني بس.
  ///
  /// ده الخيار اللي بيتعرض لما المايك مرفوض: المكالمة بتفضل قايمة وترن،
  /// والـoffer بيتبني بترانسيفر استقبال بس.
  Future<void> continueWithoutMic({String? keepWarning}) async {
    final call = _call;
    if (call == null || call.isClosed) return;
    final answered = _state.phase == CallPhase.connecting;
    // أنا المتصل ولا المستقبل؟ الاتفاق في المسار ده: المتصل هو اللي بيبعت
    // offer، والمستقبل بيرد answer. لو المستقبل بعت offer كمان يبقى فيه
    // offerين ومحدش بيوصل.
    final iAmCaller = call.callerId == _myUid;
    _mediaFailed = false;
    _setState(_state.copyWith(
      note: answered ? 'بيتوصل…' : _ringNote,
      // لو جاي من مسار القبول بنسيب التحذير ظاهر من أول لحظة: الخيارين
      // مش مربوطين بنجاح الاتصال، والمستخدم لازم يشوفهم فورًا.
      micError: keepWarning ?? '',
      canRetry: keepWarning != null,
      canFallback: false,
    ));
    try {
      await _preparePeer(allowNoMic: true, answering: !iAmCaller);
      _setAwaitingMediaChoice(false);
      if (iAmCaller) {
        final offer = await _pc!.createOffer();
        final tuned =
            RTCSessionDescription(_tuneSdp(offer.sdp ?? ''), offer.type);
        await _pc!.setLocalDescription(tuned);
        await _repo.sendSignal(
          callId: call.id,
          kind: 'offer',
          payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
        );
        _diag = _diag.copyWith(offerSentAt: DateTime.now());
      } else {
        // المستقبل: الـoffer جاي من المتصل. بنستقبله ونرد answer.
        await _drainSignals();
        for (var i = 0; i < 20 && !_remoteDescriptionSet; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500)); // design-lint: ok (توقيت شبكة/إشارات، مش حركة واجهة)
          await _drainSignals();
        }
      }
      if (answered) _startConnectTimer();
      // المكالمة ماشية سماع بس: بنسيب التحذير ظاهر عشان المستخدم يقدر
      // يجرّب المايك تاني في أي وقت من غير ما يقطع المكالمة.
      if (keepWarning != null && keepWarning.isNotEmpty) {
        _setState(_state.copyWith(micError: keepWarning, canRetry: true));
      }
    } catch (error, stack) {
      _reportCallError(error, stack, 'continue_without_mic');
      if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) {
        return;
      }
      _mediaFailed = true;
      _setState(_state.copyWith(
        note: answered ? 'بيتوصل…' : _ringNote,
        micError: startErrorMessage(error),
        canRetry: true,
      ));
    }
  }

  /// نص السيرفر لما المكالمة تترفض بسبب الحظر (errcode 42501).
  ///
  /// بنعرضه للمستخدم زي ما هو بدل «مش قادر أبدأ المكالمة» المبهمة، وممنوع
  /// يتقري كعطل شبكة: مفيش «جرّب تاني» ومفيش «ابعت رسالة صوتية» — الرسايل
  /// نفسها مرفوضة في الاتجاهين.
  static const String blockedCallText = 'مش مسموح تعمل مكالمة مع المستخدم ده';

  /// اللي بيتقال للمستخدم لما السيرفر يرفض المكالمة.
  ///
  /// محايد عن قصد: الرفض ممكن يكون لأن *هو* حظر *المتصل*، ومفيش طريقة
  /// يعرفها العميل — وقول «محظور» كان بيكشف حظر حد. الصمت أسوأ من كلمة
  /// محايدة، والكذب أسوأ من الاتنين.
  static const String callUnavailableText = 'المكالمة مش متاحة دلوقتي، جرّب بعدين';

  /// رفض السيرفر للمكالمة بسبب الحظر. بنطابق النص العربي نفسه (مش الكود
  /// لوحده): 42501 بيطلع كمان من RLS وملوش نفس المعنى.
  static bool isBlockedCallError(Object error) {
    if (error is PostgrestException) {
      if (error.code == '42501' && error.message.contains(blockedCallText)) {
        return true;
      }
    }
    return error.toString().contains(blockedCallText);
  }

  /// رسالة مفهومة للمستخدم بدل "مش قادر أبدأ" المبهة.
  ///
  /// الفحص الذري طلع إن المكالمة كانت بتفشل فورًا على الويب، والسبب مش
  /// بيبان للمستخدم. الرسالة دي بتقول السبب الحقيقي من غير ما تكشف تفاصيل
  /// تقنية زيادة.
  static String startErrorMessage(Object error) {
    // الرفض بسبب الحظر: رسالة محايدة (شوف [callUnavailableText]).
    if (isBlockedCallError(error)) return callUnavailableText;
    final text = error.toString().toLowerCase();
    if (text.contains('mic_timeout') || text.contains('timeout')) {
      return 'الميكروفون مش بيرد — اسمح له أو اقفل أي برنامج تاني بيستخدمه';
    }
    if (text.contains('permission') || text.contains('notallowed')) {
      return 'المتصفح/النظام مش سامح بالميكروفون';
    }
    if (text.contains('notfound') || text.contains('devices not found')) {
      return 'مفيش ميكروفون متاح على الجهاز';
    }
    if (text.contains('secure') || text.contains('https')) {
      return 'المكالمات محتاجة اتصال آمن (https)';
    }
    if (text.contains('no_audio_track')) {
      return 'مفيش ميكروفون شغال — اسمح للميكروفون من إعدادات المتصفح';
    }
    if (text.contains('missingplugin')) {
      return 'محرك المكالمات مش متاح على المنصة دي';
    }
    return 'مش قادر أبدأ المكالمة — جرّب تاني';
  }

  /// الأسباب المعروفة اللي مش عطل في التطبيق: إذن مايك مرفوض، مفيش جهاز،
  /// شبكة وقعت، أو المستخدم لغى. دي بتظهر للمستخدم كرسالة واضحة، ومش
  /// بتتبعت لـ Crashlytics عشان التقارير تفضل كلها أعطال حقيقية.
  static bool _expectedCallError(Object error) {
    // رفض بسبب الحظر قرار من السيرفر مش عطل: ممنوع يتسجل في Crashlytics
    // كخطأ غير متوقع.
    if (isBlockedCallError(error)) return true;
    final text = error.toString().toLowerCase();
    const known = <String>[
      'mic_timeout',
      'permission',
      'notallowed',
      'notfound',
      'devices not found',
      'no_audio_track',
      'call_aborted',
      'secure',
      'https',
      'missingplugin',
      'socketexception',
      'timeout',
      'failed host lookup',
      'clientexception',
      'connection closed',
      'connection refused',
      'connection reset',
      'connection failed',
    ];
    return known.any(text.contains);
  }

  /// خطأ مش متوقع في مسار المكالمة: بيتسجل non-fatal مع المرحلة ورقم
  /// المكالمة (رقم بيولّده السيرفر). مفيش أي محتوى رسايل ولا أسماء ولا
  /// أرقام تليفونات هنا.
  void _reportCallError(Object error, StackTrace stack, String stage) {
    if (_expectedCallError(error)) return;
    CrashReporting.recordUnexpected(
      error,
      stack,
      reason: 'call_$stage',
      stage: stage,
      callId: _call?.id ?? _state.callId,
    );
  }

  // ---------------------------------------------------------------
  // مكالمة واردة
  // ---------------------------------------------------------------
  Future<void> _onIncomingBroadcast(String callId, String? chatId) async {
    // نفس المكالمة اللي إحنا فيها: حدث متأخر أو مكرر، مش مكالمة تانية.
    // قبل كده كنا بنعدّها «مشغول» ونرفضها، والمتصل كان يسمع «الطرف التاني
    // مشغول» وهو لسه بيقبل المكالمة دي بالظبط.
    if (callId == _call?.id) return;
    if (await _busyWithLiveCall()) {
      // في مكالمة شغالة: بنرفض الجديدة ونقول للمتصل إننا مشغولين.
      unawaited(_declineAsBusy(callId));
      return;
    }
    final me = _myUid;
    if (me == null) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed || call.calleeId != me) return;
      // عرض متأخر (فات expires_at) أو رنين قديم: مش بنعرضه، وصاحبه مش
      // مستني أصلًا.
      if (call.isExpired) return;
      if (ringRowStale(call.startedAt, clock.now())) return;
      // التطبيق في الخلفية: الشاشة اللي جوه التطبيق مش حد شايفها، ومفيش
      // إشعار نظام من المسار ده — المكالمة كانت بتضيع. إشعار النظام هنا
      // بنفس المسار اللي البوش بيستخدمه (شاشة القفل وأزرار القبول/الرفض).
      if (shouldShowSystemRing(
        foreground: _foreground,
        callId: call.id,
        alreadyShownFor: _systemRungId,
      )) {
        _systemRungId = call.id;
        unawaited(CallKitService.instance.showIncoming(
          callId: call.id,
          chatId: call.chatId,
          callerId: call.callerId,
          callerName: PeerNameCache.instance.nameFor(call.callerId),
        ));
      }
      await handleIncoming(call);
    } catch (error) {
      debugPrint('[call] $error');
      // أي فشل هنا معناه إننا منعرضش مكالمة — مش بنكسر حاجة
    }
  }

  /// في مكالمة شغالة **فعلًا**؟ الحالة المحلية لوحدها مش دليل.
  ///
  /// مكالمة عالقة (الطرف التاني قفل والشبكة ضاعت، أو مكالمة صادرة ما وصلتش
  /// للسيرفر) بتسيب المرحلة `outgoing`/`connecting` للأبد. ساعتها كل مكالمة
  /// جاية كانت بتترفض تلقائيًا «مشغول»: صاحب الجهاز مش شايف رنين ولا شايف
  /// سبب. بنقرا صف المكالمة الحالية، ولو مقفول/خلص وقته بنقفلها ونستقبل
  /// الجديدة.
  Future<bool> _busyWithLiveCall() async {
    if (!_state.isBusy) return false;
    final current = _call;
    if (current == null) {
      // مرحلة شغالة بلا صف: مفيش مكالمة حقيقية، لازم نفضّي المكان.
      await _dropStuckCall();
      return false;
    }
    try {
      final row = await _repo
          .loadCall(current.id)
          .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
      if (callRowStillAlive(row, now: clock.now())) return true;
      await _dropStuckCall();
      return false;
    } catch (error) {
      debugPrint('[call] $error');
      // مقدرناش نتأكد (شبكة): بنسيب السلوك القديم — «مشغول» — عشان ما
      // نفتحش مكالمتين على نفس الجهاز.
      return true;
    }
  }

  /// بتقفل مكالمة عالقة محليًا من غير ما تسيب المستخدم في شاشة مفتوحة.
  Future<void> _dropStuckCall() async {
    if (_state.phase == CallPhase.idle) return;
    await _finish(status: 'ended', note: 'انتهت المكالمة', reason: 'stale');
  }

  /// رفض تلقائي لمكالمة جاية وأنا في مكالمة تانية.
  Future<void> _declineAsBusy(String callId) async {
    // مكالمتنا نفسها مش انشغال. الشرط على المكالمة الحالية مش على
    // [_accepting]: العلم ده بيفضل true لآخر المكالمة (بيتصفّر في إنهاء
    // المكالمة بس)، فكان بيمنع «مشغول» من أول ما نقبل مكالمة — المتصل
    // التاني كان بيسمع رنين ٤٥ ثانية بدل «مشغول».
    if (callId == _call?.id) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed) return;
      // «مشغول» تنفع بس لصف لسه بيرن.
      if (call.status != CallStatus.ringing) return;
      await _repo.updateStatus(
        callId: callId,
        status: 'declined',
        reason: 'busy',
      );
    } catch (error) {
      debugPrint('[call] $error');
    }
  }

  /// بتستدعى من شاشة المكالمة أو من CallKit لما إشعار المكالمة الواردة يفتح.
  Future<void> handleIncoming(CallSession call, {String peerName = ''}) async {
    if (_state.isBusy) return;
    // مؤقت رنين قديم لازم يموت قبل ما نسلّح واحد جديد: قبل كده كان ممكن
    // يفضل شغال ويقفل مكالمة تانية.
    _ringTimer?.cancel();
    _ringTimer = null;
    _reset();
    _call = call;
    final me = _myUid;
    final peerId = me == null ? call.callerId : call.peerOf(me);
    // الاسم من الكاش فورًا لو معانا: حدث المكالمة مش بيحمل اسم، والبروفايل
    // بيرجع بعد رحلة شبكة (١٨٨–٥٨٠ مللي مقاسة). في النافذة دي الشاشة كانت
    // بتقول «مكالمة صوتية» والإشعار «مكالمة جارية» والمستخدم مش عارف مين
    // بيتصل. الكاش مش موجود = نفس السلوك القديم بالحرف، مفيش انتظار.
    final String knownName =
        peerName.trim().isNotEmpty ? peerName : PeerNameCache.instance.nameFor(peerId);
    _setState(CallUiState(
      phase: CallPhase.incoming,
      callId: call.id,
      chatId: call.chatId,
      peerId: peerId,
      peerName: knownName,
      note: 'مكالمة صوتية واردة',
    ));
    _diag = CallDiagnostics(
      startedAt: call.startedAt,
      callId: call.id,
    );
    // اسم المتصل: الإشعار والبث مابيبعتوش اسم، فبنجيبه من البروفايل العام
    // (نفس مصدر أسماء الشات). من غيره الشاشة بتقول «مكالمة صوتية» وبس.
    // التحديث من البروفايل بيكمل في الحالة الاتنين: الكاش ممكن يكون قديم
    // (الاسم اتغيّر)، والمكالمة مش مستنية الرد.
    if (knownName.trim().isEmpty) {
      unawaited(_fillPeerName(peerId));
    }
    // مهلة الرنين قبل أي await: قبل كده كانت بتتسلّح بعد [_listenChat]، ولو
    // الاشتراك فشل (شبكة/قناة) مفيش مؤقت خالص — والمستقبل يفضل على شاشة
    // «مكالمة واردة» لمكالمة انتهت.
    _armRingTimer(call);
    _startStatusPolling(const Duration(seconds: 1));  // design-lint: ok (مهلة شبكة، مش حركة)
    try {
      await _listenChat(call.chatId);
    } catch (error) {
      debugPrint('[call] $error');
      // القناة وسيلة تسريع مش شرط: الجدول (القراءة) بيمشي المكالمة من غيرها.
    }
    // ACK الرنين: جهازنا بدأ يرن فعلًا دلوقتي، بنقول للمتصل. من غير الإشارة
    // دي المتصل مايقولش «بيرن…» وهو مش عارف إذا حد رن ولا لأ.
    unawaited(_sendRingAck(call));
  }

  /// مؤقت الرنين عند المستقبل، مربوط بـ[ringDeadlineFor] (الصف) مش بلحظة
  /// العرض. لما يضرب بنقفل المكالمة «فائتة» محليًا وعلى السيرفر.
  void _armRingTimer(CallSession call) {
    _ringTimer?.cancel();
    _ringTimer = null;
    var remaining = ringDeadlineFor(call).difference(clock.now());
    if (remaining.isNegative) remaining = Duration.zero;
    _ringTimer = callDeadline(
      remaining,
      () => ringTimedOutAsMissed(_state.phase,
          answered: _call?.answeredAt != null),
      () => unawaited(_finish(
        status: 'missed',
        note: 'مكالمة فائتة',
        reason: 'no_answer',
      )),
    );
  }

  /// بتبعت إشارة `ringing` للمتصل: «الجهاز ده بدأ يرن خلاص».
  ///
  /// ده اللي بيحوّل حالة المتصل من «جاري الاتصال…» لـ«بيرن…». الإشارة
  /// نوع جديد في `call_signals` (patch_113). لو الباتش مش متطبّق على
  /// السيرفر، الإرسال بيرجع خطأ والكلام بيفضل «جاري الاتصال…» لحد ما
  /// الطرف التاني يرد: المكالمة نفسها مش بتتأثر.
  Future<void> _sendRingAck(CallSession call) async {
    if (_ringAckSentFor == call.id) return;
    _ringAckSentFor = call.id;
    try {
      await _repo.sendSignal(callId: call.id, kind: 'ringing');
    } catch (error) {
      debugPrint('[call] ring ack failed: $error');
    }
  }

  /// نص حالة المتصل: «بيرن…» بعد ACK من جهاز المستلم وبس.
  String get _ringNote => _ringAcked ? 'بيرن…' : 'جاري الاتصال…';

  /// بيجيب اسم الطرف التاني لو مش معانا من الشات، وبس لو المكالمة لسه
  /// مفتوحة على نفس المرحلة.
  Future<void> _fillPeerName(String uid) async {
    if (uid.isEmpty) return;
    String name = '';
    try {
      final names = await _repo.namesFor(<String>[uid]);
      name = names[uid]?.trim() ?? '';
    } catch (error) {
      debugPrint('[call] $error');
      return;
    }
    if (name.isEmpty) return;
    const live = <CallPhase>[
      CallPhase.incoming,
      CallPhase.outgoing,
      CallPhase.connecting,
      CallPhase.active,
    ];
    if (!live.contains(_state.phase)) return;
    if (_state.peerId != uid || _state.peerName.isNotEmpty) return;
    _setState(_state.copyWith(peerName: name));
  }

  /// متابعة صف المكالمة من الجدول كل ١٫٥ ثانية.
  ///
  /// البث على `chat:<id>` ممكن يضيع: القناة بتكون لسه بتشترك لما الطرف
  /// التاني يقبل، أو الشبكة بتقطع لحظة. الجدول هو المصدر المضمون، فبنقراه
  /// لحد ما المكالمة تقفل. وبنستخدمه كمان لسحب الإشارات اللي بثها ضاع.
  void _startStatusPolling([
    Duration interval = const Duration(milliseconds: 1500), // design-lint: ok (توقيت شبكة/إشارات، مش حركة واجهة)
  ]) {
    _pollTimer?.cancel();
    _pollTimer = null;
    // نفس فحص [_pollIncoming]: التطبيق في الخلفية مفيش حد شايف شاشته،
    // والإشعار بيمسك المكالمة هناك. من غير الفحص ده قبول من شاشة القفل كان
    // بيسيب قراءة لجدول المكالمات كل ٥ ثواني طول المكالمة.
    //
    // الفحص عند التنفيذ مش عند التسليح: لو إشارة الرجوع للمقدمة ماوصلتش
    // (الويب)، الدورة بترجع لوحدها بدل ما المكالمة تتجمّد على «بيتوصل…».
    _pollTimer = Timer.periodic(interval, (_) {
      if (!_foreground || pageHidden) return;
      unawaited(_pollCall());
    });
  }

  Future<void> _pollCall() async {
    final call = _call;
    if (call == null) return;
    final phase = _state.phase;
    if (phase == CallPhase.ended || phase == CallPhase.idle) return;
    if (_pollCallInFlight) return;
    _pollCallInFlight = true;
    try {
      // بمهلة: قراءة علّقت (شبكة وقعت في نص الطلب) كانت بتخلّي
      // `_pollCallInFlight` عالق على true، وكل دورة بعدها بترجع فورًا —
      // يعني المتصل يفضل على «جاري الاتصال…» والمكالمة خلصت عند الطرف
      // التاني من زمان.
      final fresh = await _repo
          .loadCall(call.id)
          .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
      if (fresh == null) {
        // الصف مش موجود (اتمسح أو بقى مش مرئي): الشاشة والمايك كانوا
        // بيفضلوا مفتوحين للأبد. قراءة واحدة ممكن تكون شبكة، تلاتة ورا
        // بعض معناها إن المكالمة مالهاش صف خلاص.
        _missingPolls++;
        if (_missingPolls >= 3) {
          _missingPolls = 0;
          await _finish(
            status: 'ended',
            note: 'انتهت المكالمة',
            reason: 'gone',
          );
        }
        return;
      }
      _missingPolls = 0;
      // مهلة الرنين مصدرها الصف: المؤقت المحلي ممكن يضيع (التطبيق اتجمّد،
      // أو الحالة اتغيّرت ولغته)، والصف بيفضل شايف الحقيقة.
      if (_state.phase == CallPhase.incoming &&
          fresh.status == CallStatus.ringing &&
          ringExpired(ringDeadlineFor(fresh), clock.now())) {
        await _finish(
          status: 'missed',
          note: 'مكالمة فائتة',
          reason: 'no_answer',
        );
        return;
      }
      // في أي مرحلة لسه مفتوحة — الجارية كمان: عشان إعادة التفاوض بعد
      // iceRestart والمرشحين اللي بيوصلوا متأخر. من غيرها كان الـoffer
      // الجديد بيتقرا من الجدول ما حدش بياخده والاتصال ما بيرجعش.
      _enqueue(_drainSignals);
      if (fresh.status == call.status) return;
      _call = fresh;
      await _onRemoteStatus(fresh.status);
    } catch (error) {
      debugPrint('[call] $error');
      // الشبكة وقعت لحظة: المحاولة الجاية بعد دورة المؤقت
    } finally {
      _pollCallInFlight = false;
    }
  }

  Future<void> acceptIncoming() async {
    final call = _call;
    if (call == null || _state.phase != CallPhase.incoming) return;
    _accepting = true;
    _ringTimer?.cancel();
    _ringTimer = null;
    // الشاشة الأول، والشبكة بعدها — نفس ترتيب _finish تحت: الزرار كان
    // بيفضل «قبول» طول ما النداء في الطريق، فالمستخدم يدوس تاني والضغطة
    // التانية بتتجاهل. أي فشل تحت في catch بيقفل المكالمة، فمفيش حالة
    // معلّقة على «بيتوصل».
      _setState(_state.copyWith(phase: CallPhase.connecting, note: 'بيتوصل…'));
    try {
      // أول حاجة وأهم حاجة: القبول على السيرفر (status + answered_at).
      await _repo.updateStatus(callId: call.id, status: 'accepted');
      // تأكيد إن القبول وصل السيرفر فعلًا: لو الصف لسه مش accepted،
      // المكالمة هتقفل عند انتهاء الرنين والطرف التاني هيشوف «مشغول».
      final after = await _repo.loadCall(call.id);
      if (after == null || after.status != CallStatus.accepted) {
        await _finish(
          status: 'failed',
          note: 'الرد مش اتسجل على السيرفر — جرّب تاني',
          reason: 'accept_not_saved',
        );
        return;
      }
      try {
        await _preparePeer();
      } catch (error, stack) {
        // المايك فشل بعد القبول: المكالمة مقبولة فعلًا ومسجلة accepted،
        // فممنوع نقفلها. بنكمّل سماع بس (ترانسيفر استقبال) ونسيب للمستخدم
        // خيار «جرّب المايك تاني».
        _reportCallError(error, stack, 'accept_media');
        _mediaFailed = true;
        final message = startErrorMessage(error);
        _setState(_state.copyWith(
          note: 'بيتوصل…',
          micError: message,
          canRetry: true,
        ));
        await continueWithoutMic(keepWarning: message);
        return;
      }
      // الإشارة (offer) ممكن تكون اتكتبت قبل ما نشترك: بنسحبها من الجدول.
      await _drainSignals();
      if (!_remoteDescriptionSet) {
        // لسه موصلش: بنحاول كام مرة قصيرة قبل ما نستسلم
        for (var i = 0; i < 10 && !_remoteDescriptionSet; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500)); // design-lint: ok (توقيت شبكة/إشارات، مش حركة واجهة)
          await _drainSignals();
        }
      }
      if (!_remoteDescriptionSet) {
        await _finish(
          status: 'failed',
          note: 'الاتصال فشل',
          reason: 'no_offer',
        );
        return;
      }
      _startConnectTimer();
    } catch (error, stack) {
      // سبب حقيقي للمستخدم (ميكروفون مرفوض/مش موجود/مش بيرد) بدل «الاتصال
      // فشل» المبهمة، ومعاه أزرار الإعدادات والرسالة الصوتية.
      _reportCallError(error, stack, 'accept');
      await _finish(
        status: 'failed',
        note: startErrorMessage(error),
        reason: 'accept_failed',
        canFallback: true,
      );
    }
  }

  Future<void> declineIncoming() async {
    // الرفض مالوش معنى بعد القبول: لو ضغطة رفض وصلت متأخرة (إشعار قديم،
    // أو شاشة واردة اتكررت) مش بنقفل مكالمة شغالة بيها.
    if (_state.phase != CallPhase.incoming || _accepting) return;
    // والصف نفسه ممكن يقول إن المكالمة اتقبلت خلاص.
    if (_call?.answeredAt != null) {
      await hangUp();
      return;
    }
    await _finish(
      status: 'declined',
      note: 'مرفوضة',
      reason: 'declined',
      optimistic: true,
    );
  }

  /// عرض مكالمة واردة من إشعار بوش والتطبيق في المقدمة.
  ///
  /// الحالة دي بتحصل لما قناة الريلتايم تكون واقعة: الإشعار بيسدّ المكان،
  /// وبنعرض الشاشة جوه التطبيق بدل شاشة النظام.
  /// [peerName] اسم المتصل لو معانا من الإشعار (الحمولة فيها `caller_name`)،
  /// بدل ما نستنى استعلام البروفايل والاسم يطلع فاضي في الأول.
  Future<void> showIncomingById(String callId, {String peerName = ''}) async {
    if (callId.isEmpty) return;
    if (await _busyWithLiveCall()) {
      // في مكالمة شغالة: «مشغول» بدل السكوت، والمتصل مايفضلش يرن ٤٥ ثانية.
      unawaited(_declineAsBusy(callId));
      return;
    }
    final me = _myUid;
    if (me == null) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed || call.isExpired) return;
      if (call.calleeId != me) return;
      await handleIncoming(call, peerName: peerName);
    } catch (error) {
      debugPrint('[call] $error');
      // لو فشلنا نجيبه، الإشعار نفسه مش هيظهر ومش بنكسر حاجة
    }
  }

  /// قبول من إشعار CallKit (التطبيق كان مقفول أو في الخلفية).
  Future<void> acceptFromCallKit(String callId) async {
    if (callId.isEmpty) return;
    // لسه مفيش جلسة (التطبيق كان مقفول واتفتح دلوقتي): بنحفظ القرار
    // وينفّذ أول ما الاشتراك يبدأ بدل ما يضيع.
    if (_myUid == null) {
      _pendingCallKitAccept = callId;
      return;
    }
    if (_call?.id != callId) {
      try {
        final call = await _repo.loadCall(callId);
        if (call == null || call.isClosed) return;
        await handleIncoming(call);
      } catch (error) {
      debugPrint('[call] $error');
        return;
      }
    }
    await acceptIncoming();
  }

  /// رفض من إشعار CallKit.
  /// «إنهاء» من شاشة القفل أو شاشة النظام.
  ///
  /// قبل كده كان بيتحوّل لـ[declineFromCallKit]، واللي بيرجع فورًا لو
  /// الحالة مش `incoming` أو لو الصف مش `ringing`. النتيجة: المستخدم
  /// يدوس الأحمر في شاشة القفل، الإشعار يختفي، والمكالمة تكمل بصوت
  /// والمايك مفتوح لحد ما الطرف التاني يقفل.
  Future<void> endFromCallKit(String callId) async {
    if (callId.isEmpty) return;
    final current = _call;
    if (current != null && current.id == callId) {
      final phase = _state.phase;
      if (phase != CallPhase.idle && phase != CallPhase.ended) {
        await hangUp();
      }
      return;
    }
    // مش المكالمة الحالية: سيب الرفض العادي يتصرف (صف لسه بيرن عندي).
    await declineFromCallKit(callId);
  }

  Future<void> declineFromCallKit(String callId) async {
    if (callId.isEmpty || _accepting) return;
    if (_myUid == null) {
      _pendingCallKitDecline = callId;
      return;
    }
    if (_call?.id == callId) {
      await declineIncoming();
      return;
    }
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed) return;
      // رفض من إشعار لصف مش بيرن خلاص (اتقبل أو اتوصل): مش بنلمسه.
      if (call.status != CallStatus.ringing || call.answeredAt != null) return;
      // أنا المتصل في الصف ده: إشعار «رفض» جالي متأخر مش معناه إني رفضت.
      // دي إلغاء من المتصل، ولو مايكي فشل تبقى فشلت.
      if (call.callerId == _myUid) {
        // أنا المتصل: ده إلغاء مني، مش فشل مايك.
        await _repo.updateStatus(
          callId: call.id,
          status: 'missed',
          reason: 'canceled',
        );
        await _repo.sendSignal(callId: call.id, kind: 'bye');
        return;
      }
      await _repo.updateStatus(
        callId: call.id,
        status: 'declined',
        reason: 'declined',
      );
      await _repo.sendSignal(callId: call.id, kind: 'bye');
    } catch (error) {
      debugPrint('[call] $error');
    }
  }

  /// مهلة الرنين من شاشة النظام (CallKit): مكالمة فائتة.
  ///
  /// مسارها منفصل عن الرفض: الرفض قرار من المستخدم («مرفوضة» عند المتصل)،
  /// والمهلة معناها إن حد ما ردّش («مفيش رد» / «مكالمة فائتة»). قبل كده
  /// الاتنين كانوا بيكتبوا declined، فالمتصل كان بيشوف رفض في مكالمة
  /// محدش لمسها.
  Future<void> timeoutFromCallKit(String callId) async {
    if (callId.isEmpty) return;
    if (_call?.id == callId &&
        (_state.phase == CallPhase.incoming ||
            _state.phase == CallPhase.connecting)) {
      if (_call?.answeredAt != null) {
        // اتقبلت في اللحظة الأخيرة: دي نهاية عادية مش فائتة.
        await _finish(status: 'ended', note: 'انتهت المكالمة', reason: 'hangup');
        return;
      }
      await _finish(status: 'missed', note: 'مكالمة فائتة', reason: 'no_answer');
      return;
    }
    if (_myUid == null) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed) return;
      if (call.calleeId != _myUid) return;
      if (call.status != CallStatus.ringing || call.answeredAt != null) return;
      await _repo.updateStatus(
        callId: callId,
        status: 'missed',
        reason: 'no_answer',
      );
      await _repo.sendSignal(callId: callId, kind: 'bye');
    } catch (error) {
      debugPrint('[call] $error');
      // الصف هيتقفل لوحده مع انتهاء مدة الرنين
    }
  }

  /// إنهاء من أي طرف (أو إلغاء قبل الرد).
  Future<void> hangUp() async {
    if (_endGuard.isEnding(_endKey)) {
      // إنهاء سابق لسه بيكتب في الشبكة: الشاشة بتتقفل فورًا بدل ما الزرار
      // يبان كأنه مش شغال.
      if (_state.phase != CallPhase.ended) {
        _setState(_state.copyWith(phase: CallPhase.ended, note: 'انتهت المكالمة'));
      }
      return;
    }
    final phase = _state.phase;
    // إلغاء قبل الرد مش "مكالمة انتهت": اللي كان بيرن فاته مكالمة، ولازم
    // تبان في السجل كفائتة.
    // إلغاء المتصل قبل الرد: المتصل شايفها «ألغيتها» (من end_reason)،
    // والمستقبِل شايفها «مكالمة فائتة» — نفس واتساب.
    final status = phase == CallPhase.outgoing
        ? 'missed'
        : endStatusFor(phase, answered: _call?.answeredAt != null);
    await _finish(
      status: status,
      note: phase == CallPhase.outgoing ? 'اتلغت' : 'انتهت المكالمة',
      reason: phase == CallPhase.outgoing ? 'canceled' : 'hangup',
      // أول ضغطة بتقفل الشاشة على طول والطلب بيكمل في الخلفية.
      optimistic: true,
    );
  }

  // ---------------------------------------------------------------
  // أزرار المكالمة
  // ---------------------------------------------------------------
  void toggleMute() {
    final stream = _localStream;
    // مفيش تراك صوت (المكالمة ماشية «سماع بس»): الزرار مالوش معنى، بس
    // السكوت أسوأ من الرفض — بنقول السبب والطريق بدل ما الضغطة تضيع.
    if (stream == null || stream.getAudioTracks().isEmpty) {
      _notify('المايك مش شغال في المكالمة دي — دوس «جرّب المايك تاني».');
      return;
    }
    final next = !_state.muted;
    for (final track in stream.getAudioTracks()) {
      track.enabled = !next;
    }
    _setState(_state.copyWith(muted: next));
  }

  /// هل المنصة بتدعم تحويل الصوت للسماعة؟ على الويب مفيش تحكم موثوق،
  /// فالزرار بيتشال بدل ما يبقى زرار بيكدب.
  bool get supportsSpeakerToggle => !kIsWeb;

  Future<void> toggleSpeaker() async {
    if (!supportsSpeakerToggle) return;
    final next = !_state.speakerOn;
    // فشل التحويل: ما نغيّرش حالة الزرار عشان ما نكدبش على المستخدم
    if (!await _applySpeakerRoute(next)) {
      _notify('مش قادر أحوّل الصوت للسماعة على الجهاز ده');
      return;
    }
    _setState(_state.copyWith(speakerOn: next));
  }

  /// تحويل الصوت بين السماعة والأذن. بترجّع نجح ولا لأ.
  Future<bool> _applySpeakerRoute(bool on) async {
    if (!supportsSpeakerToggle) return false;
    try {
      await Helper.setSpeakerphoneOn(on);
      return true;
    } catch (error) {
      debugPrint('[call] $error');
      return false;
    }
  }

  // ---------------------------------------------------------------
  // Peer connection
  // ---------------------------------------------------------------
  /// بترجّع iceServers من Edge Function `ice-servers`، وبتستخدم الكاش
  /// لحد ما الـttl يخلص. أي فشل (شبكة، صلاحية، دالة مش منشورة) بيرجّع
  /// القائمة الاحتياطية المكتوبة في الكود.
  Future<List<Map<String, dynamic>>> _resolveIceServers() async {
    await _loadTurnUsage();
    final fetchedAt = _iceFetchedAt;
    final fresh = fetchedAt != null &&
        _iceTtlSeconds > 0 &&
        DateTime.now().difference(fetchedAt).inSeconds < _iceTtlSeconds - 60;
    if (!fresh) {
      try {
        final response = await _db.functions.invoke('ice-servers');
        final data = response.data;
        if (data is Map) {
          final servers = normalizeIceServers(data['ice_servers']);
          if (servers.isNotEmpty) {
            _ice = servers;
            _iceFetchedAt = DateTime.now();
            _iceTtlSeconds = (data['ttl_seconds'] as num?)?.toInt() ?? 3600;
          }
        }
      } catch (error) {
        debugPrint('ice-servers call failed: $error');
        // كود الرد مهم للتشخيص: 401/403 = صلاحية أو دعوة، 429 = حدود،
        // 5xx = مشكلة عند الدالة نفسها.
        var status = 0;
        var message = '';
        try {
          status = ((error as dynamic).status as int?) ?? 0;
        } catch (error) {
      debugPrint('[call] $error');
    }
        try {
          message = ((error as dynamic).message as String?) ?? '';
        } catch (error) {
      debugPrint('[call] $error');
    }
        _diag = _diag.copyWith(
          iceHttpStatus: status,
          iceError: message.length > 80 ? message.substring(0, 80) : message,
        );
      }
    }

    // بنفصل STUN عن TURN: المحاولة الأولى STUN بس (بتوفر الكوتة)، وTURN
    // بيتضاف لما الاتصال المباشر يفشل.
    final stun = <Map<String, dynamic>>[];
    final turn = <Map<String, dynamic>>[];
    for (final server in _ice) {
      final urls = _urlsOf(server);
      if (urls.any((url) => url.startsWith('turn:'))) {
        turn.add(server);
      } else if (urls.any((url) => url.startsWith('stun:'))) {
        stun.add(server);
      }
    }
    _stunServers = stun.isNotEmpty
        ? stun
        : iceServers
            .where((server) =>
                _urlsOf(server).every((url) => url.startsWith('stun:')))
            .toList();
    _turnServers = turn;
    _diag = _diag.copyWith(
      turnServers: turn.length,
      iceSource: _iceFetchedAt != null ? 'function' : 'fallback',
    );
    // مفيش سيرفر وسيط متاح خالص: بنحاول مباشر ونقول للمستخدم. الكوتة
    // مش سبب نمنع TURN (شوف shouldEscalateToTurn).
    _turnUnavailable = _turnServers.isEmpty;
    return _stunServers;
  }

  /// تصنيف الجودة من أرقام WebRTC. بسيطة ومقصودة: المستخدم محتاج يعرف
  /// "المكالمة كويسة/متوسطة/وحشة" مش الأرقام.
  static CallQuality qualityFrom({
    required double rttSeconds,
    required double lossPercent,
  }) {
    if (rttSeconds <= 0 && lossPercent <= 0) return CallQuality.unknown;
    if (rttSeconds > 0.5 || lossPercent > 8) return CallQuality.poor;
    if (rttSeconds > 0.25 || lossPercent > 3) return CallQuality.fair;
    return CallQuality.good;
  }

  static List<String> _urlsOf(Map<String, dynamic> server) {
    final urls = server['urls'];
    if (urls is String) return <String>[urls];
    if (urls is List) return urls.whereType<String>().toList();
    return const <String>[];
  }

  /// عدّاد البايتات المترحّلة عبر TURN، محفوظ على الجهاز عشان يفضل بين
  /// تشغيلات التطبيق. ما بيظهرش للمستخدم في أي مكان.
  Future<void> _loadTurnUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final storedMonth = prefs.getString(_turnMonthKey);
      final storedBytes = prefs.getInt(_turnBytesKey) ?? 0;
      _turnBytesUsed = turnBytesForMonth(
        storedMonth: storedMonth,
        storedBytes: storedBytes,
        now: DateTime.now(),
      );
      // شهر جديد: بنكتب العدّاد صفر ومفتاح الشهر الجديد، عشان السقف ما
      // يفضلش مقفول للأبد على الجهاز.
      if (_turnBytesUsed != storedBytes ||
          storedMonth != _currentTurnMonth()) {
        _lastRelayBytes = 0;
        await prefs.setInt(_turnBytesKey, _turnBytesUsed);
        await prefs.setString(_turnMonthKey, _currentTurnMonth());
      }
    } catch (error) {
      debugPrint('[call] $error');
      _turnBytesUsed = 0;
    }
  }

  Future<void> _saveTurnUsage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_turnBytesKey, _turnBytesUsed);
      await prefs.setString(_turnMonthKey, _currentTurnMonth());
    } catch (error) {
      debugPrint('[call] $error');
    }
  }

  /// مفتاح الشهر الحالي زي `2026-12`.
  static String _currentTurnMonth([DateTime? at]) {
    final now = at ?? DateTime.now();
    final month = now.month < 10 ? '0${now.month}' : '${now.month}'; // numerals-lint: ok (مفتاح شهر تقني للسيرفر، مش بيتعرض)
    return '${now.year}-$month'; // numerals-lint: ok (نفس المفتاح التقني)
  }

  /// العدّاد اللي بنبدأ بيه الشهر ده: عدّاد الشهر اللي فات ما بيتحملش على
  /// الشهر الجديد. مفتاح ناقص أو غير معروف (تحديث من نسخة قديمة) بيبدأ من
  /// صفر.
  static int turnBytesForMonth({
    required String? storedMonth,
    required int storedBytes,
    required DateTime now,
  }) {
    if (storedMonth != _currentTurnMonth(now)) return 0;
    return storedBytes < 0 ? 0 : storedBytes;
  }

  /// هل نضيف TURN دلوقتي؟ المعيار الوحيد وجود سيرفر وسيط. الكوتة ما بتقفلش
  /// TURN خالص: بنحاول المباشر الأول دايماً، وبعدها الوسيط حتى لو الكوتة
  /// خلصت.
  static bool shouldEscalateToTurn({
    required bool usingTurn,
    required bool hasTurnServers,
  }) =>
      !usingTurn && hasTurnServers;

  /// تطبيع رد الدالة: `urls` ممكن تيجي نص أو مصفوفة، والاتنين صالحين
  /// لـRTCPeerConnection. بترجّع صيغة واحدة يستخدمها المحرك.
  static List<Map<String, dynamic>> normalizeIceServers(Object? raw) {
    if (raw is! List) return const <Map<String, dynamic>>[];
    final out = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final urls = item['urls'];
      final List<String> list;
      if (urls is String) {
        if (urls.trim().isEmpty) continue;
        list = <String>[urls.trim()];
      } else if (urls is List) {
        list = urls
            .whereType<String>()
            .map((url) => url.trim())
            .where((url) => url.isNotEmpty)
            .toList();
        if (list.isEmpty) continue;
      } else {
        continue;
      }
      final entry = <String, dynamic>{
        'urls': list.length == 1 ? list.first : list,
      };
      final username = item['username'];
      final credential = item['credential'];
      if (username is String && username.isNotEmpty) {
        entry['username'] = username;
      }
      if (credential is String && credential.isNotEmpty) {
        entry['credential'] = credential;
      }
      out.add(entry);
    }
    return out;
  }

  /// إعدادات RTCPeerConnection من مكان واحد.
  ///
  /// ليه دالة مش خريطة مكرّرة: الترقية لـTURN وإعادة المحاولة بعد فشل ICE
  /// بيستخدموا `setConfiguration`، ونسيان `iceTransportPolicy` هناك كان
  /// بيرجّع المسار المباشر على بيانات الموبايل بعد ما كنا قفلناه. الإعداد
  /// الكامل (`full`) للاتصال الجديد بس: `bundlePolicy` و`rtcpMuxPolicy`
  /// مينفعش يتغيّروا بعد الإنشاء.
  static Map<String, dynamic> iceConfiguration({
    required List<Map<String, dynamic>> stun,
    required List<Map<String, dynamic>> turn,
    required bool relayOnly,
    bool includeTurn = false,
    bool full = false,
  }) {
    return <String, dynamic>{
      'iceServers': <Map<String, dynamic>>[
        ...stun,
        if (includeTurn) ...turn,
      ],
      'iceTransportPolicy': relayOnly ? 'relay' : 'all',
      'sdpSemantics': 'unified-plan',
      if (full) 'bundlePolicy': 'max-bundle',
      if (full) 'rtcpMuxPolicy': 'require',
    };
  }

  /// بياخد إذن المايك ويرجّع الستريم، أو null لو المستخدم رفض أو مفيش مايك.
  ///
  /// بيتنادى من المتصل **قبل** ما صف المكالمة يتكتب، عشان الإذن ما يبقاش
  /// جوه نافذة الرنين: قبل كده كان getUserMedia بيتنفذ بعد الصف، فالطرف
  /// التاني يشوف مكالمة جاية والمتصل لسه مستني الإذن من غير ما يبعت offer.
  Future<MediaStream?> _acquireMic() async {
    try {
      final s = await navigator.mediaDevices
          .getUserMedia(<String, dynamic>{
            // معالجة الصوت زي واتساب: إزالة الضوضاء ورفع الصوت تلقائيًا
            // شغالين. كانوا مقفولين، والنتيجة عند الطرف التاني صوت واطي
            // وفيه دوشة (أغلب شكوى «الصوت فيه مشكلة»).
            'audio': <String, dynamic>{
              'echoCancellation': true,
              'noiseSuppression': true,
              'autoGainControl': true,
            },
            'video': false,
          })
          .timeout(const Duration(seconds: 12)); // design-lint: ok (مهلة شبكة، مش حركة)
      if (s.getAudioTracks().isEmpty) {
        try {
          await s.dispose();
        } catch (error) {
      debugPrint('[call] $error');
    }
        return null;
      }
      return s;
    } catch (error, stack) {
      debugPrint('[call] $error');
      _reportCallError(error, stack, 'acquire_mic');
      return null;
    }
  }

  /// الإعداد لسه مستمر على مكالمة قفلت أو اتغيّرت: بنقفل اللي اتفتح في
  /// السكوت (ستريم/اتصال) ونوقف الإعداد.
  ///
  /// بيتنادى بعد كل `await` طويل جوه [_preparePeer]: المستخدم بيقفل المكالمة
  /// والمتصفح لسه بيرد على إذن المايك أو الدالة بترجع iceServers.
  Future<void> _abortSetupIfAbandoned(
    String? setupCallId, {
    MediaStream? stream,
    RTCPeerConnection? pc,
  }) async {
    if (!setupAbandoned(
      phase: _state.phase,
      setupCallId: setupCallId,
      currentCallId: _call?.id,
    )) {
      return;
    }
    if (pc != null) {
      try {
        await pc.close();
      } catch (error) {
        debugPrint('[call] $error');
      }
    }
    final local = stream ?? _localStream;
    // الستريم ده مش بتاع المكالمة الحالية: بنشيله من الخدمة قبل ما نقفله
    // عشان مكالمة جديدة ما تلاقيهوش في إيدها.
    if (stream != null && identical(_localStream, stream)) _localStream = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        try {
          await track.stop();
        } catch (error) {
          debugPrint('[call] $error');
        }
      }
      try {
        await local.dispose();
      } catch (error) {
        debugPrint('[call] $error');
      }
    }
    throw StateError('call_aborted');
  }

  Future<void> _preparePeer({
    bool allowNoMic = false,
    bool answering = false,
    MediaStream? stream,
    bool skipMic = false,
  }) async {
    if (_pc != null) return;
    // مين المكالمة اللي بنجهّز لها: لو اتغيّرت أو قفلت وإحنا مستنيين
    // المتصفح، اللي اتفتح في السكوت بيتقفل.
    final setupCallId = _call?.id;
    // صوت طبيعي: مانع الصدى بس. كتم الضجيج وتعديل الكسب بيتشالوا عشان
    // الصوت يفضل طبيعي زي مكالمة عادية (قرار صاحب المشروع).
    //
    // [stream] بيجي جاهز من المتصل (إذن المايك اتاخد قبل الصف). [skipMic]
    // معناه مفيش طلب مايك هنا خالص: يا معانا ستريم، يا المكالمة سماع بس.
    var micStream = stream;
    if (!skipMic && micStream == null) {
      // مهلة: المتصفح ساعات بيسأل عن إذن الميكروفون وبيعلّق للأبد (تاب
      // متخفي، أو جهاز الميكروفون مقفول من برنامج تاني). من غير المهلة دي
      // الشاشة تفضل «بيتوصل…» والصف يفضل accepted من غير نهاية.
      try {
        micStream = await navigator.mediaDevices
            .getUserMedia(<String, dynamic>{
              // نفس إعدادات _acquireMic: المعالجة شغالة عشان الصوت يوصل
              // واضح وبعلو ثابت، مش واطي وفيه دوشة.
              'audio': <String, dynamic>{
                'echoCancellation': true,
                'noiseSuppression': true,
                'autoGainControl': true,
              },
              'video': false,
            })
            .timeout(const Duration(seconds: 12)); // design-lint: ok (مهلة شبكة، مش حركة)
      } on TimeoutException {
        if (!allowNoMic) throw StateError('mic_timeout');
        micStream = null;
      } catch (error) {
        // المايك مرفوض/مش موجود: لو المستخدم اختار «استمر بدون مايك»
        // بنكمل من غير صوت محلي.
        if (!allowNoMic) rethrow;
        micStream = null;
      }
    }
    // المتصفح ممكن يرجع ستريم من غير أي تراك صوت (إذن مرفوض/مفيش جهاز)،
    // ولو كملنا كده المكالمة هتبقى صامتة من غير ما حد يعرف.
    if (micStream != null && micStream.getAudioTracks().isEmpty) {
      try {
        await micStream.dispose();
      } catch (error) {
      debugPrint('[call] $error');
    }
      micStream = null;
      if (!allowNoMic) throw StateError('no_audio_track');
    }
    // المكالمة اتلغت والمستخدم مستني المتصفح يرد على إذن المايك: بنقفل
    // الستريم فورًا بدل ما يفضل مفتوح من غير مكالمة.
    if (micStream == null && !allowNoMic) {
      throw StateError('no_audio_track');
    }
    if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) {
      for (final track
          in micStream?.getTracks() ?? const <MediaStreamTrack>[]) {
        try {
          track.stop();
        } catch (error) {
      debugPrint('[call] $error');
    }
      }
      try {
        await micStream?.dispose();
      } catch (error) {
      debugPrint('[call] $error');
    }
      throw StateError('call_aborted');
    }
    _localStream = micStream;

    await _resolveIceServers();
    await _abortSetupIfAbandoned(setupCallId, stream: micStream);
    // مفيش سيرفر وسيط خالص: المستخدم لازم يعرف إن المكالمة ممكن تفشل على
    // شبكات مقفولة. لو فيه وسيط (حتى لو الكوتة خلصت) مفيش داعي للتحذير.
    if (_turnUnavailable != _state.turnUnavailable) {
      _setState(_state.copyWith(turnUnavailable: _turnUnavailable));
    }
    // نوع الشبكة: على بيانات الموبايل بنجبر السيرفر الوسيط من أول لحظة،
    // لأن الاتصال المباشر ورا CGNAT بيفشل والانتظار بيطوّل الرنين.
    _policy = CallIcePolicy.forNetwork(
      await detectCallNetwork(),
      hasTurnServers: _turnServers.isNotEmpty,
    );
    await _abortSetupIfAbandoned(setupCallId, stream: micStream);
    _diag = _diag.copyWith(
      networkKind: _policy.kind,
      relayOnly: _policy.relayOnly,
    );
    final pc = await createPeerConnection(iceConfiguration(
      stun: _stunServers,
      turn: _turnServers,
      relayOnly: _policy.relayOnly,
      includeTurn: _policy.relayOnly,
      full: true,
    ));
    // المكالمة قفلت والمستخدم مش مستني: الاتصال الجديد ده مالوش صاحب.
    await _abortSetupIfAbandoned(setupCallId, stream: micStream, pc: pc);

    try {
      final local = _localStream;
      if (local != null) {
        for (final track in local.getAudioTracks()) {
          // الكتم بيفضل مع المستخدم: أي ستريم جديد (إعادة محاولة المايك)
          // بياخد نفس حالة الزرار بدل ما يرجع شغال وهو مكتوم.
          track.enabled = audioTrackEnabledFor(muted: _state.muted);
          await pc.addTrack(track, local);
        }
      } else if (!answering) {
        // سماع بس (إحنا اللي بنبعت offer): بنعلن إننا نستقبل صوت ومش بنبعت
        // حاجة. اللي بيرد answer مابيضيفش ترانسيفر: الـm-lines لازم تيجي من
        // الـoffer بالترتيب، وإلا الـanswer يترفض.
        await pc.addTransceiver(
          kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
          init: RTCRtpTransceiverInit(
            direction: TransceiverDirection.RecvOnly,
          ),
        );
      }
    } catch (error) {
      // الاتصال اتفتح وما اكتملش: يتقفل فورًا، وإلا بيفضل عايش من غير
      // مرجع (تسريب) ومعاه المايك شغال.
      try {
        await pc.close();
      } catch (closeError) {
        debugPrint('[call] $closeError');
      }
      rethrow;
    }

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      if (candidate.candidate!.contains('typ relay')) {
        _relayInPlay = true;
        _localRelayCandidates++;
        _diag = _diag.copyWith(localRelayCandidates: _localRelayCandidates);
      }
      _localCandidates.add(<String, dynamic>{
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
      // بنستنى ٣٠٠ مللي (أو اكتمال الجمع) وبنبعتهم مرة واحدة.
      _iceFlush?.cancel();
      _iceFlush = Timer(const Duration(milliseconds: 300), () { // design-lint: ok (توقيت شبكة/إشارات، مش حركة واجهة)
        unawaited(_flushLocalCandidates());
      });
    };

    pc.onTrack = (event) {
      // صوت بس: مش محتاجين نعرض تراك، بس بنحتفظ بالستريم عشان نعرف
      // إن الصوت وصل فعلًا (وبيتقفل مع المكالمة).
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
        _attachRemoteAudio(_remoteStream!);
      }
    };

    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _connectTimer?.cancel();
        _dropTimer?.cancel();
        _markActive();
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        // محاولة تانية بدل ما نقفل فورًا: فشل ICE كتير بيتحل بـiceRestart
        // على نفس المكالمة (خصوصًا لو الشبكة بدّلت مسارها في نص الرنين).
        unawaited(_retryIceOrFail());
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // انقطاع مؤقت: بنستنى شوية قبل ما نقفل، ممكن يرجع.
        _dropTimer?.cancel();
        // محاولة إعادة اتصال سريعة قبل ما نستسلم
        unawaited(() async {
          try {
            await _pc?.restartIce();
          } catch (error) {
      debugPrint('[call] $error');
    }
        }());
        _dropTimer = Timer(const Duration(seconds: 20), () { // design-lint: ok (مهلة شبكة، مش حركة)
          if (_state.phase == CallPhase.active ||
              _state.phase == CallPhase.connecting) {
            unawaited(_finish(
              status: 'ended',
              note: 'انقطع الاتصال',
              reason: 'disconnected',
            ));
          }
        });
      }
    };

    _pc = pc;
  }

  /// فشل الاتصال: بنعيد المحاولة بـiceRestart مرة واحدة، وبعدها رسالة واضحة.
  Future<void> _retryIceOrFail() async {
    final pc = _pc;
    final call = _call;
    final open = call != null &&
        !call.isClosed &&
        (_state.phase == CallPhase.connecting || _state.phase == CallPhase.active);
    if (pc == null ||
        !shouldRetryIce(
          attempts: _iceRetries,
          maxAttempts: _maxIceRetries,
          callStillOpen: open,
        )) {
      await _finish(
        status: 'failed',
        note: _policy.relayOnly
            ? 'الاتصال فشل عن طريق السيرفر الوسيط — جرّب تاني'
            : 'الاتصال فشل — جرّب تاني',
        reason: 'ice_failed',
        canFallback: true,
      );
      return;
    }
    _iceRetries++;
    _diag = _diag.copyWith(iceRetries: _iceRetries);
    _setState(_state.copyWith(note: 'بيحاول يوصل تاني…'));
    try {
      await pc.setConfiguration(iceConfiguration(
        stun: _stunServers,
        turn: _turnServers,
        relayOnly: _policy.relayOnly,
        includeTurn: true,
      ));
      await pc.restartIce();
      await _renegotiateAfterIceRestart(pc);
      _connectTimer?.cancel();
      _connectTimer = callDeadline(
        connectWait,
        () =>
            _state.phase == CallPhase.connecting ||
            _state.phase == CallPhase.active,
        () => unawaited(_finish(
          status: 'failed',
          note: 'الاتصال فشل — جرّب تاني',
          reason: 'connect_timeout',
          canFallback: true,
        )),
      );
    } catch (error) {
      debugPrint('ice retry failed: $error');
      await _finish(
        status: 'failed',
        note: 'الاتصال فشل — جرّب تاني',
        reason: 'ice_failed',
        canFallback: true,
      );
    }
  }

  /// بتضبط انتظار قرار المايك ومعاها مؤقته: ٣٠ ثانية ومافيش اختيار =
  /// «سماع بس»، بدل مكالمة مفتوحة بلا نهاية محتملة.
  void _setAwaitingMediaChoice(bool value) {
    _awaitingMediaChoice = value;
    _mediaChoiceTimer?.cancel();
    _mediaChoiceTimer = null;
    if (!value) return;
    _mediaChoiceTimer = Timer(
      const Duration(seconds: 30), // design-lint: ok (مهلة شبكة، مش حركة)
      () => unawaited(_resolveMediaChoiceByTimeout()),
    );
  }

  /// انتهت مهلة قرار المايك: بنكمّل «سماع بس»؛ ولو ده فشل كمان، بنقفل
  /// المكالمة برسالة واضحة بدل ما تفضل معلّقة من غير أي مؤقت.
  Future<void> _resolveMediaChoiceByTimeout() async {
    if (!_awaitingMediaChoice) return;
    final phase = _state.phase;
    if (phase != CallPhase.outgoing && phase != CallPhase.connecting) return;
    _setAwaitingMediaChoice(false);
    _notify('مفيش اختيار في المايك — المكالمة هتكون سماع بس');
    final warning = _state.micError;
    await continueWithoutMic(keepWarning: warning.isEmpty ? null : warning);
    if (!_mediaFailed) return;
    final after = _state.phase;
    if (after == CallPhase.ended || after == CallPhase.idle) return;
    await _finish(
      status: 'failed',
      note: 'المكالمة فشلت — المايك مش شغال',
      reason: 'mic_failed',
      canFallback: true,
    );
  }

  void _startConnectTimer() {
    // مفيش مايك ومفيش offer لسه: إحنا مستنيين المستخدم يختار «جرّب تاني»
    // أو «استمر بدون مايك»، مش مستنيين اتصال. مؤقت الاتصال هنا كان بيقفل
    // المكالمة قبل ما ياخد قراره.
    if (_awaitingMediaChoice) return;
    _connectTimer?.cancel();
    _turnEscalationTimer?.cancel();
    _turnEscalationTimer = null;
    // المباشر بياخد ٣ ثواني، وبعدها بنضيف الوسيط على نفس الاتصال بدل ما
    // نستنى المهلة كاملة. الاتنين بيشتغلوا مع بعض بعد كده.
    if (shouldEscalateToTurn(
      usingTurn: _usingTurn,
      hasTurnServers: _turnServers.isNotEmpty,
    )) {
      _turnEscalationTimer = Timer(turnEscalationDelay, () {
        if (_state.phase != CallPhase.connecting) return;
        if (_usingTurn) return;
        unawaited(_escalateToTurn());
      });
    }
    _connectTimer = callDeadline(
      connectWait,
      () => _state.phase == CallPhase.connecting,
      () => unawaited(_finish(
        status: 'failed',
        note: _relayInPlay
            ? 'الاتصال فشل — جرّب تاني'
            : 'مفيش اتصال مباشر — جرّب شبكة تانية',
        reason: 'connect_timeout',
        canFallback: true,
      )),
    );
  }

  /// المحاولة التانية: بنضيف TURN على نفس الاتصال ونعيد جمع المرشحين.
  /// ده بيوفر الكوتة لأننا مش بنستخدم السيرفر الوسيط غير لما المباشر ما
  /// يتصلش في `turnEscalationDelay`.
  Future<void> _escalateToTurn() async {
    final pc = _pc;
    if (pc == null) return;
    _turnEscalationTimer?.cancel();
    _turnEscalationTimer = null;
    _usingTurn = true;
    _setState(_state.copyWith(
      note: 'بيتوصل عن طريق سيرفر وسيط…',
      turnUnavailable: false,
    ));
    try {
      await pc.setConfiguration(iceConfiguration(
        stun: _stunServers,
        turn: _turnServers,
        relayOnly: _policy.relayOnly,
        includeTurn: true,
      ));
      await pc.restartIce();
      await _renegotiateAfterIceRestart(pc);
      _connectTimer?.cancel();
      _connectTimer = callDeadline(
        connectWait,
        () => _state.phase == CallPhase.connecting,
        () => unawaited(_finish(
          status: 'failed',
          note: 'الاتصال فشل — جرّب تاني',
          reason: 'connect_timeout',
          canFallback: true,
        )),
      );
    } catch (error) {
      debugPrint('turn escalation failed: $error');
      await _finish(
        status: 'failed',
        note: 'مفيش اتصال مباشر — جرّب شبكة تانية',
        reason: 'connect_timeout',
        canFallback: true,
      );
    }
  }

  /// بعد `iceRestart` لازم offer جديد يحمل الـICE الجديد. من غير الـoffer
  /// المرشحين بيتولّدوا ومحدش بياخدهم، والاتصال ما بيرجعش أبدًا والمكالمة
  /// تفضل «بيحاول يوصل تاني…» لحد ما المهلة تقفلها.
  ///
  /// المتصل بس اللي يبعت: لو الاتنين بعتوا في نفس اللحظة، كل واحد بيستقبل
  /// offer وهو عنده offer محلي — glare، والـSDP بيتلخبط والمكالمة تقع.
  Future<void> _renegotiateAfterIceRestart(RTCPeerConnection pc) async {
    final call = _call;
    if (call == null) return;
    final isCaller = call.callerId == _myUid;
    if (!shouldSendIceRestartOffer(
      isCaller: isCaller,
      callOpen: !call.isClosed,
    )) {
      return;
    }
    final offer = await pc.createOffer();
    final tuned = RTCSessionDescription(_tuneSdp(offer.sdp ?? ''), offer.type);
    await pc.setLocalDescription(tuned);
    await _repo.sendSignal(
      callId: call.id,
      kind: 'offer',
      payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
    );
    _diag = _diag.copyWith(offerSentAt: DateTime.now());
  }

  /// بنسيب شوية وقت للجمع، وبعدين بنكتب مرشحينا في صف واحد.
  /// بيقرا إحصاءات الاتصال: هل بنعدي على relay، وكام بايت اتحوّل.
  ///
  /// العدّاد ده داخلي بس (مش بيظهر للمستخدم)، وبيتحفظ عشان الكوتة
  /// المجانية تتحسب صح بين تشغيلات التطبيق.
  Future<void> _sampleUsage() async {
    final pc = _pc;
    if (pc == null) return;
    try {
      final reports = await pc.getStats();
      var relay = false;
      final candidateTypes = <String, String>{};
      var bytes = 0;
      var remoteAudio = 0;
      var rtt = 0.0;
      var loss = 0.0;
      var jitter = 0.0;
      var pairLocal = '';
      var pairRemote = '';
      for (final report in reports) {
        final values = report.values;
        if (report.type == 'local-candidate' ||
            report.type == 'remote-candidate') {
          final type = values['candidateType'];
          if (type is String) candidateTypes[report.id] = type;
        } else if (report.type == 'transport') {
          final sent = values['bytesSent'];
          final received = values['bytesReceived'];
          if (sent is num) bytes += sent.toInt();
          if (received is num) bytes += received.toInt();
        } else if (report.type == 'inbound-rtp') {
          // الصوت الواصل من الطرف التاني: ده اللي بيقول إذا كان حد بيسمع
          // حد ولا المكالمة «جارية» على الفاضي.
          final kind = values['kind'] ?? values['mediaType'];
          if (kind == null || kind == 'audio') {
            final inBytes = values['bytesReceived'];
            if (inBytes is num) remoteAudio += inBytes.toInt();
          }
          final lost = values['packetsLost'];
          final received = values['packetsReceived'];
          if (lost is num && received is num && (lost + received) > 0) {
            loss = lost / (lost + received) * 100;
          }
          final jitterValue = values['jitter'];
          if (jitterValue is num) jitter = jitterValue.toDouble() * 1000;
        } else if (report.type == 'candidate-pair') {
          final selected = values['selected'] == true ||
              values['nominated'] == true ||
              values['state'] == 'succeeded';
          if (!selected) continue;
          final pairRtt = values['currentRoundTripTime'];
          if (pairRtt is num) rtt = pairRtt.toDouble();
          final localId = values['localCandidateId'];
          final remoteId = values['remoteCandidateId'];
          if (localId is String) pairLocal = candidateTypes[localId] ?? '';
          if (remoteId is String) pairRemote = candidateTypes[remoteId] ?? '';
          for (final key in <String>['localCandidateId', 'remoteCandidateId']) {
            final id = values[key];
            if (id is String && candidateTypes[id] == 'relay') relay = true;
          }
        }
      }
      if (relay) _relayInPlay = true;
      _remoteAudioBytes = remoteAudio;
      _diag = _diag.copyWith(
        candidatePairType: pairLocal.isNotEmpty
            ? pairLocal
            : (pairRemote.isNotEmpty ? pairRemote : ''),
        localCandidateType: pairLocal,
        remoteCandidateType: pairRemote,
        rttMs: rtt * 1000,
        jitterMs: jitter,
        lossPercent: loss,
        audioBytes: bytes,
      );

      // مؤشر الجودة: من زمن الذهاب والعودة وفقد الباكت.
      final quality = qualityFrom(rttSeconds: rtt, lossPercent: loss);
      if (quality != _state.quality) {
        _setState(_state.copyWith(quality: quality));
      }
      // تكييف البت ريت: الشبكة تعبت؟ المكالمة الجاية بتبتدي أهدى بدل ما
      // نقطع. (تغيير البت ريت في نص المكالمة مش متاح في نسخة البلجن دي
      // لأن مفيش getParameters.)
      if (quality == CallQuality.poor) {
        _opusBitrate = _opusBitrateLow;
        _goodSamples = 0;
      } else if (quality == CallQuality.good) {
        _goodSamples++;
        if (_goodSamples >= 2) _opusBitrate = _opusBitrateHigh;
      } else {
        _goodSamples = 0;
      }

      if (!_relayInPlay) return;
      if (bytes > _lastRelayBytes) {
        _turnBytesUsed += bytes - _lastRelayBytes;
        _lastRelayBytes = bytes;
        await _saveTurnUsage();
      }
    } catch (error) {
      debugPrint('call stats failed: $error');
    }
  }

  Future<void> _flushLocalCandidates() async {
    final call = _call;
    if (call == null || _localCandidates.isEmpty) return;
    final batch = List<Map<String, dynamic>>.from(_localCandidates);
    _localCandidates.clear();
    try {
      await _repo.sendSignal(
        callId: call.id,
        kind: 'ice',
        payload: <String, dynamic>{'candidates': batch},
      );
    } catch (error) {
      debugPrint('[call] $error');
      // الشبكة وقعت: المرشحين بيرجعوا للدور ويتكتبوا في المحاولة الجاية.
      // اللي بيرجع هو اللي اتبعت بس + اللي اتضاف والطلب في الطريق. قبل كده
      // كان `..clear()..addAll(...)` بيقرا الليستة **بعد** المسح، فالمرشحين
      // اللي وصلوا وسط الطلب كانوا بيضيعوا.
      final retry = mergeUnsentCandidates(
        pending: _localCandidates,
        unsent: batch,
      );
      _localCandidates
        ..clear()
        ..addAll(retry);
      _scheduleIceFlushRetry();
    }
  }

  /// إعادة محاولة كتابة المرشحين اللي فشلت بعد ثانيتين، بشرط إن المكالمة
  /// لسه مفتوحة (مفيش داعي نبعت مرشحين لمكالمة خلصت).
  void _scheduleIceFlushRetry() {
    final call = _call;
    if (call == null || call.isClosed) return;
    if (_iceFlush?.isActive ?? false) return;
    _iceFlush = Timer(const Duration(seconds: 2), () { // design-lint: ok (مهلة شبكة، مش حركة)
      unawaited(_flushLocalCandidates());
    });
  }

  /// تحديد بت ريت الصوت في SDP.
  ///
  /// ب=AS:28 يعني ٢٨ كيلوبت/ثانية للسطر كله، و maxaveragebitrate=24000
  /// لترميز Opus. من غير السطرين، Opus بياخد ~٣٢-٤٠ كيلوبت/ثانية وبياكل
  /// من باقة TURN المجانية بسرعة.
  static String _tuneSdp(String sdp) {
    if (sdp.isEmpty) return sdp;
    var out = sdp;
    if (!out.contains('b=AS:40')) {
      out = out.replaceFirstMapped(
        RegExp(r'(m=audio[^\r\n]*\r?\n)'),
        (match) => '${match[1]}b=AS:40\r\n',
      );
    }
    if (out.contains('maxaveragebitrate=')) {
      out = out.replaceAll(
        RegExp(r'maxaveragebitrate=\d+'),
        'maxaveragebitrate=$_opusBitrate',
      );
    } else {
      out = out.replaceFirstMapped(
        RegExp(r'(a=fmtp:\d+ [^\r\n]*)'),
        (match) => '${match[1]};maxaveragebitrate=$_opusBitrate',
      );
    }
    // FEC بيخفف القطع لو باكت ضاع، وبيسيب الجودة معقولة على شبكة ضعيفة.
    if (!out.contains('useinbandfec=')) {
      out = out.replaceFirstMapped(
        RegExp(r'(a=fmtp:\d+ [^\r\n]*)'),
        (match) => '${match[1]};useinbandfec=1',
      );
    }
    return out;
  }

  /// على الويب: توصيل صوت الطرف التاني بعنصر تشغيل حقيقي.
  ///
  /// البلجن على الويب مابيشغّلش الصوت لوحده زي الموبايل: بيعمل عنصر `<audio>`
  /// جوه `RTCVideoRenderer` بس، والتطبيق مكانش بيعمل ولا واحد. يعني المكالمة
  /// كانت بتتصل والشاشة تقول «جارية» ومحدش بيسمع حاجة.
  void _attachRemoteAudio(MediaStream stream) {
    if (!kIsWeb) return;
    try {
      final renderer = _webRemoteAudio ?? RTCVideoRenderer();
      _webRemoteAudio = renderer;
      unawaited(() async {
        try {
          await renderer.initialize();
          renderer.srcObject = stream;
        } catch (error) {
          debugPrint('[call] web remote audio: $error');
        }
      }());
    } catch (error) {
      debugPrint('[call] $error');
    }
  }

  /// حراسة الصوت الواصل: المكالمة بتوصل والشاشة بتقول «جارية» ومفيش صوت.
  ///
  /// ده أكثر عيب بيربك المستخدم: مفيش خطأ يظهر، فمش عارف المشكلة عنده ولا
  /// عندنا ولا في الشبكة. بعد [Timeouts.callAudioWatchdog] بنقرا إحصاءات
  /// الاتصال، ولو مفيش ولا بايت صوت داخل بنقول له بصراحة.
  void _startAudioWatchdog() {
    _audioWatchdogTimer?.cancel();
    _audioWatchdogTimer = null;
    if (_audioWatchdogFired) return;
    _audioWatchdogTimer = Timer(Timeouts.callAudioWatchdog, () {
      _audioWatchdogTimer = null;
      unawaited(() async {
        if (_state.phase != CallPhase.active) return;
        await _sampleUsage();
        if (_remoteAudioBytes > 0) return;
        if (_state.phase != CallPhase.active) return;
        _audioWatchdogFired = true;
        _diag = _diag.copyWith(remoteAudioSilent: true);
        _setState(_state.copyWith(
          audioWarning:
              'مفيش صوت واصل من الطرف التاني — جرّب واي فاي أو اقفل المكالمة وافتحها',
        ));
      }());
    });
  }

  void _markActive() {
    if (_state.phase == CallPhase.active) return;
    _diag = _diag.copyWith(iceConnectedAt: DateTime.now());
    _setState(_state.copyWith(phase: CallPhase.active, note: ''));
    // المكالمة بقت متصلة: مفيش داعي نقرا الجدول كل ثانية.
    _startStatusPolling(statusPollInterval(CallPhase.active));
    // المسار الصوتي بيتطبّق في الاتجاهين: السماعة لو المستخدم اختارها،
    // وسماعة الأذن غير كده. قبل كده «مقفول» مكانش بيطبّق حاجة أصلًا، فلو
    // مسار الجهاز فاضل على السماعة من مكالمة قديمة أو من تطبيق تاني، المكالمة
    // تطلع عالية من غير ما حد يطلبها — والمستخدم يحسبها عيب في الصوت.
    if (supportsSpeakerToggle) {
      unawaited(_applySpeakerRoute(_state.speakerOn));
    }
    _startAudioWatchdog();
    _startHeartbeat();
    unawaited(_sampleUsage());
    _usageTimer?.cancel();
    _usageTimer = Timer.periodic(
      const Duration(seconds: 30), // design-lint: ok (مهلة شبكة، مش حركة)
      (_) => unawaited(_sampleUsage()),
    );
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) { // design-lint: ok (مهلة شبكة، مش حركة)
      _setState(_state.copyWith(
        duration: _state.duration + const Duration(seconds: 1), // design-lint: ok (مهلة شبكة، مش حركة)
      ));
    });
  }

  // ---------------------------------------------------------------
  // الإشارات
  // ---------------------------------------------------------------
  Future<void> _listenChat(String chatId) async {
    if (_chatChannel != null) return;
    final channel = _db.channel(
      'chat:$chatId',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel
        .onBroadcast(
          event: 'call_signal',
          callback: (payload) {
            final map = _asMap(payload);
            if (map == null) return;
            if (!isSignalForCall(
              payload: map,
              callId: _call?.id,
              myUid: _myUid,
            )) {
              return;
            }
            // البث بقى شايل الإشارة نفسها: بنطبقها فورًا من غير رحلة قراءة.
            // لو وصلت مش بالترتيب (أو مفيش payload لسه) بنرجع للجدول.
            final signalId = (map['signal_id'] as num?)?.toInt();
            final signalPayload = map['payload'];
            final kind = map['kind'] as String?;
            if (signalId != null &&
                kind != null &&
                signalPayload is Map &&
                signalId == _lastSignalId + 1 &&
                _pc != null) {
              _enqueue(() => _applyBroadcastSignal(
                    signalId: signalId,
                    kind: kind,
                    payload: Map<String, dynamic>.from(signalPayload),
                  ));
              return;
            }
            _enqueue(_drainSignals);
          },
        )
        .onBroadcast(
          event: 'call_changed',
          callback: (payload) {
            final map = _asMap(payload);
            if (map == null) return;
            if (map['call_id'] != _call?.id) return;
            final status = callStatusFrom(map['status'] as String?);
            _enqueue(() => _onRemoteStatus(status));
          },
        );
    channel.subscribe();
    _chatChannel = channel;
  }

  void _enqueue(Future<void> Function() task) {
    _chain = _chain.then((_) => task()).catchError(
      (Object error, StackTrace stack) {
        // مهمة إشارات وقعت: الشاشة بتكمل، ولو الخطأ مش شبكة ولا إلغاء
        // يبقى ده عطل في معالجة الإشارات ولازم يبان.
        _reportCallError(error, stack, 'signal_task');
      },
    );
  }

  Future<void> _onRemoteStatus(CallStatus status) async {
    final call = _call;
    if (call == null) return;
    // المكالمة اتقفلت عندنا خلاص: مفيش حالة جديدة تغيّر الشاشة.
    if (_state.phase == CallPhase.ended || _state.phase == CallPhase.idle) return;
    switch (status) {
      case CallStatus.accepted:
        // جهاز تاني على نفس الحساب رد: المكالمة بقت شغالة هناك. بنقفل
        // الرنين هنا محليًا بس، من غير أي كتابة على السيرفر.
        if (_state.phase == CallPhase.incoming) {
          await _dismissRingingElsewhere();
          break;
        }
        // المتصل: الطرف التاني رد، بنستنى الـ answer والاتصال
        if (_state.phase == CallPhase.outgoing) {
          _ringTimer?.cancel();
          _setState(_state.copyWith(phase: CallPhase.connecting, note: 'بيتوصل…'));
          // مايك المتصل كان فشل: بنحاول تاني دلوقتي بدل ما نستسلم. وبنعيد
          // تسليح سقف قرار المايك: من غيره المحاولة الفاشلة كانت بتسيب
          // المكالمة مفتوحة بلا مؤقت اتصال ولا مؤقت إنهاء.
          if (_mediaFailed) {
            _setAwaitingMediaChoice(true);
            unawaited(retryMedia());
            break;
          }
          _startConnectTimer();
        }
        break;
      case CallStatus.declined:
        // ممكن يكون الطرف التاني مشغول في مكالمة تانية
        final reason = await _declineReason();
        await _finish(
          status: 'declined',
          note: reason == 'busy' ? 'الطرف التاني مشغول' : 'مرفوضة',
          reason: 'declined',
        );
        break;
      case CallStatus.missed:
        await _finish(status: 'missed', note: 'مفيش رد', reason: 'no_answer');
        break;
      case CallStatus.failed:
        await _finish(
          status: 'failed',
          note: 'فشلت المكالمة',
          reason: 'failed',
        );
        break;
      case CallStatus.ended:
        if (_state.phase != CallPhase.ended) {
          // المتصل قفل قبل ما نرد: دي مكالمة فائتة عندنا، مش «انتهت».
          final missed = _state.phase == CallPhase.incoming;
          await _finish(
            status: missed ? 'missed' : 'ended',
            note: missed ? 'مكالمة فائتة' : 'انتهت المكالمة',
            reason: 'ended',
          );
        }
        break;
      case CallStatus.ringing:
        break;
    }
  }

  /// جهاز تاني على نفس الحساب رد على المكالمة: الرنين هنا بيقف محليًا.
  ///
  /// مفيش أي كتابة على السيرفر: الصف `accepted` والجهاز اللي رد هو اللي
  /// بيديره، وأي كتابة من هنا (`_finish`) كانت هتكتب `ended` على مكالمة
  /// شغالة وتقفلها للطرفين.
  Future<void> _dismissRingingElsewhere() async {
    final call = _call;
    final channel = _chatChannel;
    _chatChannel = null;
    _reset();
    _emit(const CallUiState(phase: CallPhase.idle));
    await _releasePeer();
    await _closeChatChannel(channel);
    if (call != null) {
      await CallKitService.instance.endCall(call.id);
    }
  }

  Future<String?> _declineReason() async {
    final call = _call;
    if (call == null) return null;
    try {
      final fresh = await _repo.loadCall(call.id);
      return fresh?.endReason;
    } catch (error) {
      debugPrint('[call] $error');
      return null;
    }
  }

  /// تطبيق إشارة وصلت جاهزة في البث (بدون قراءة من الجدول).
  Future<void> _applyBroadcastSignal({
    required int signalId,
    required String kind,
    required Map<String, dynamic> payload,
  }) async {
    final call = _call;
    if (call == null || _pc == null) return;
    if (signalId <= _lastSignalId) return;
    try {
      await _applySignal(CallSignalRow.fromMap(<String, dynamic>{
        'id': signalId,
        'call_id': call.id,
        'from_user': payload['from_user'] ?? '',
        'kind': kind,
        'payload': payload,
      }));
      _appliedSignalIds.add(signalId);
      _lastSignalId = signalId;
    } catch (error) {
      debugPrint('[call] $error');
      // التطبيق فشل: القراءة من الجدول هي اللي هتحاول تاني
      unawaited(_drainSignals());
    }
  }

  Future<void> _drainSignals() async {
    final call = _call;
    if (call == null) return;
    final fetched = await _repo
        .fetchSignals(call.id, afterId: _lastSignalId)
        .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
    // لسه مفيش peer connection (المتصل مايكه فشل، أو المستقبل لسه بيرن):
    // بنطبّق اللي مابيحتاجش اتصال (ACK الرنين والوداع) وبنسيب الباقي في
    // الجدول. قبل كده كان الشرط بيمنع السحب كله، فالمتصل اللي ميديا فشلت
    // كان بيفضل على «جاري الاتصال…» والمستقبل رد خلاص.
    final rows = _pc == null
        ? fetched.takeWhile(signalAppliesWithoutPeer).toList()
        : fetched;
    if (rows.isEmpty) return;
    _lastSignalId = await applySignalsInOrder(
      rows: rows,
      cursor: _lastSignalId,
      myUid: _myUid,
      applied: _appliedSignalIds,
      apply: _applySignal,
      onError: (error, stack) =>
          _reportCallError(error, stack, 'signal_apply'),
    );
  }

  Future<void> _applySignal(CallSignalRow row) async {
    // ACK الرنين مالوش علاقة بالـpeer connection: ممكن يوصل والمتصل لسه
    // بيجهّز الميديا، فلازم يتطبّق قبل شرط `pc != null` تحت.
    if (row.kind == 'ringing') {
      if (_state.phase == CallPhase.outgoing && !_ringAcked) {
        _ringAcked = true;
        _setState(_state.copyWith(note: 'بيرن…'));
      }
      return;
    }
    final pc = _pc;
    if (pc == null) return;
    switch (row.kind) {
      case 'offer':
        final sdp = row.payload['sdp'] as String?;
        if (sdp == null || sdp.isEmpty) return;
        await pc.setRemoteDescription(RTCSessionDescription(sdp, 'offer'));
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
        final answer = await pc.createAnswer();
        final tuned = RTCSessionDescription(_tuneSdp(answer.sdp ?? ''), answer.type);
        await pc.setLocalDescription(tuned);
        await _repo.sendSignal(
          callId: row.callId,
          kind: 'answer',
          payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
        );
        _startConnectTimer();
        break;
      case 'answer':
        final sdp = row.payload['sdp'] as String?;
        if (sdp == null || sdp.isEmpty) return;
        await pc.setRemoteDescription(RTCSessionDescription(sdp, 'answer'));
        _remoteDescriptionSet = true;
        await _flushPendingCandidates();
        break;
      case 'ice':
        final batch = row.payload['candidates'];
        final items = batch is List
            ? batch
            : <dynamic>[row.payload];
        for (final item in items) {
          if (item is! Map) continue;
          final candidate = item['candidate'] as String?;
          if (candidate == null || candidate.isEmpty) continue;
          if (candidate.contains('typ relay')) _relayInPlay = true;
          _remoteCandidates++;
          _diag = _diag.copyWith(remoteCandidates: _remoteCandidates);
          final ice = RTCIceCandidate(
            candidate,
            item['sdpMid'] as String?,
            (item['sdpMLineIndex'] as num?)?.toInt(),
          );
          if (_remoteDescriptionSet) {
            try {
              await pc.addCandidate(ice);
            } catch (error) {
      debugPrint('[call] $error');
    }
          } else {
            _pendingCandidates.add(ice);
          }
        }
        break;
      case 'bye':
        if (_state.phase != CallPhase.ended) {
          final status = endStatusForBye(
            _state.phase,
            answered: _call?.answeredAt != null,
          );
          await _finish(
            status: status,
            note: status == 'missed' ? 'مكالمة فائتة' : 'انتهت المكالمة',
            reason: status == 'missed' ? 'no_answer' : 'bye',
          );
        }
        break;
    }
  }

  Future<void> _flushPendingCandidates() async {
    final pc = _pc;
    if (pc == null) return;
    for (final candidate in _pendingCandidates) {
      try {
        await pc.addCandidate(candidate);
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
    _pendingCandidates.clear();
  }

  // ---------------------------------------------------------------
  // الإنهاء والتنظيف
  // ---------------------------------------------------------------
  /// [optimistic]: المستخدم لغى/أنهى بنفسه.
  ///
  /// الشاشة بتتغيّر من غير أي انتظار، والطلب (bye + الحالة) بيكمل في
  /// الخلفية، والشاشة بتقفل على طول. قبل كده كل ضغطة كانت بتستنى قراءة
  /// الصف من السيرفر وبعدين ٤ نداءات شبكة، فالإلغاء يبان كأنه ما اشتغلش.
  Future<void> _finish({
    required String status,
    required String note,
    String? reason,
    bool canFallback = false,
    bool optimistic = false,
    // الحالات اللي مش عطل (زي الحظر) مالهاش «جرّب تاني»: الزرار بيوعد
    // بمحاولة معروفة إنها هترفض بنفس الرسالة.
    bool allowRetry = true,
  }) async {
    // نفس المكالمة بتتقفل خلاص: مفيش حاجة تتعمل تاني. مكالمة تانية ليها
    // مفتاحها هي، فمابتتأثرش بإنهاء لسه بيكتب في الخلفية.
    final endKey = _endKey;
    if (!_endGuard.begin(endKey)) return;
    final call = _call;
    // «كانت متصلة» بتتقرا من السيرفر كمان: لو الصف عليه answered_at يبقى
    // الطرفين اتوصلوا فعلًا، حتى لو الحالة المحلية عند الطرف اللي بينهي
    // لسه مش active (شاشة اتأخرت، أو الحدث جاله متأخر). من غير كده كان
    // إنهاء مكالمة متصلة بيتكتب declined، والسجل يقول إن حد رفض وهو رد.
    final wasConnected =
        _state.phase == CallPhase.active || call?.answeredAt != null;
    // المدة من الصف (answered_at → آخر لحظة) مش من عدّاد الواجهة.
    final duration = callDurationFor(
      answeredAt: call?.answeredAt,
      endedAt: DateTime.now(),
      ticked: _state.duration,
    );
    final peerId = _state.peerId;
    final peerName = _state.peerName;
    // مكالمة وصلت فعلًا وخلصت: «انتهت المكالمة» والمدة، مش «مرفوضة».
    // أي رفض/فشل بيوصل بعد ما الطرفين اتوصلوا بيتقري كنهاية عادية، والصف
    // بيتقفل ended، فالسجل والشاشة ما يقولوش إن حد رفض وهو رد.
    // رفض على مكالمة اتقبلت = تناقض. لو الصف على السيرفر عليه answered_at،
    // أي مسار بيحاول يكتب declined بيتحول لإنهاء عادي. ده بيمنع أي حدث
    // متأخر أو مؤقت إنه يقفل مكالمة شغالة ويكتب «مرفوضة».
    // «مفيش رد» و«مرفوضة» مش قرار نهائي من عندنا: الصف هو الحقيقة. لو
    // الطرف التاني رد في اللحظة الأخيرة (قبول وصل متأخر عندنا)، المكالمة
    // «انتهت» مش «فائتة» — والطرفين لازم يقولوا نفس الكلام.
    if (!optimistic &&
        call != null &&
        !call.isClosed &&
        (status == 'declined' || reason == 'no_answer')) {
      try {
        final fresh = await _repo.loadCall(call.id);
        if (fresh != null && fresh.answeredAt != null) {
          status = 'ended';
          note = 'انتهت المكالمة';
          reason = 'hangup';
        }
      } catch (error) {
      debugPrint('[call] $error');
        // مقدرناش نتأكد: بنكمل بالحالة المحلية
      }
    }
    if (wasConnected) {
      status = 'ended';
      note = 'انتهت المكالمة';
      reason ??= 'hangup';
    } else if (_mediaFailed &&
        status != 'failed' &&
        reason != 'canceled' &&
        // مكالمة محدش رد عليها فائتة مهما كان مايك المتصل: قبل كده الحالة
        // كانت بتتحول failed/mic_failed والشاشة بتقول «مفيش رد».
        reason != 'no_answer') {
      // المايك هو اللي فشل: مفيش حد رفض ومفيش حد فاته حاجة. الطرف التاني
      // لازم يشوف «فشلت المكالمة»، مش «مرفوضة».
      //
      // لكن لو المستخدم لغى بنفسه (reason=canceled) فده إلغاء مش فشل مايك،
      // حتى لو مايكه كان فاشل في نفس المكالمة.
      status = 'failed';
      reason = 'mic_failed';
    }
    // المستقبل اللي ما ردّش: مفيش «انتهت» في سجله (شوف [endStatusForSide]).
    final sideStatus = endStatusForSide(
      status: status,
      answered: call?.answeredAt != null,
      iAmCallee: call != null && call.calleeId == _myUid,
      phase: _state.phase,
    );
    if (sideStatus != status) {
      status = sideStatus;
      note = 'مكالمة فائتة';
      reason = 'no_answer';
    }
    // الإلغاء مش فشل: مفيش زرار «جرّب تاني»، والشاشة بتقفل لوحدها.
    final retryable = allowRetry &&
        !wasConnected &&
        reason != 'canceled' &&
        (canFallback ||
            status == 'declined' ||
            status == 'missed' ||
            status == 'failed');

    _cancelCallTimers();

    // الشاشة الأول، والشبكة بعدها: لو الكتابة علّقت (شبكة واقعة) الشاشة
    // كانت تفضل على «بيرن…» وزرار الإلغاء مايعملش حاجة.
    _setState(CallUiState(
      phase: CallPhase.ended,
      callId: call?.id,
      chatId: call?.chatId,
      peerId: peerId,
      peerName: peerName,
      note: note,
      duration: duration,
      canFallback: canFallback,
      canRetry: retryable,
      closeNow: optimistic,
    ));

    // المايك يتقفل الأول. تحت في الدالة لحد ٤ نداءات شبكة، كل واحد بمهلة
    // ٤ ثواني = ١٦ ثانية والمايك لسه محجوز بعد ما المستخدم قفل المكالمة،
    // والجهاز يقول لأي تطبيق تاني «الميكروفون مستخدم».
    // إلغاء قبل ما الصف يتكتب (وانت لسه في إذن المايك): مفيش صف، فالمكالمة
    // ماكانتش بتظهر في السجل خالص. بنسجّلها مقفولة من الأول — البوش
    // بيفلتر على status = ringing، فالمستقبل مش هيتنبه.
    if (call == null && status == 'missed' && reason == 'canceled') {
      unawaited(_logCancelledCall(chatId: _state.chatId, calleeId: peerId));
    }
    final work = _afterEnd(
      call: call,
      status: status,
      reason: reason,
      duration: duration,
      wasConnected: wasConnected,
      optimistic: optimistic,
      endKey: endKey,
    );
    if (optimistic) {
      // الطلب بيكمل في الخلفية: المستخدم شاف الشاشة بتقفل من أول ضغطة.
      unawaited(work);
      return;
    }
    await work;
  }

  Future<void> _logCancelledCall({
    required String? chatId,
    required String? calleeId,
  }) async {
    if (chatId == null || calleeId == null) return;
    try {
      await _repo
          .logCancelledCall(chatId: chatId, calleeId: calleeId)
          .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
    } catch (error) {
      debugPrint('[call] $error');
    }
  }

  /// الجزء اللي المستخدم مش مستني منه حاجة: المايك والكتابة على الشبكة.
  Future<void> _afterEnd({
    required CallSession? call,
    required String status,
    required String? reason,
    required Duration duration,
    required bool wasConnected,
    required bool optimistic,
    required String endKey,
  }) async {
    // الإنهاء بقى بيشتغل في الخلفية، ومكالمة جديدة ممكن تبدأ قبل ما يخلص:
    // بناخد القناة والأرقام بتاعت المكالمة دي قبل أي await، فاللي بيخلص
    // متأخر ما يلمسش مكالمة تانية.
    final channel = _chatChannel;
    _chatChannel = null;
    final usedRelay = _relayInPlay;
    final diag = _diag;
    // الصوت بيرجع للمسار الافتراضي: من غير كده مكبر الصوت يفضل شغال على
    // المكالمة الجاية والشاشة بتقول إنه مقفول.
    final speakerWasOn = _state.speakerOn;
    await _releasePeer();
    if (speakerWasOn) await _applySpeakerRoute(false);

    try {
      if (call != null && !call.isClosed) {
        // bye لكل نهاية يعرفها الطرف التاني فورًا. ماعدا الرفض: ده
        // بيتقال بالحالة عشان المتصل يشوف «مرفوضة» مش «انتهت».
        //
        // الإشارة والحالة في try منفصلين: قبل كده فشل `bye` كان بيعدّي
        // على كتابة الحالة، والصف يفضل مفتوح على السيرفر والشاشة مقفولة.
        if (wasConnected || status != 'declined') {
          try {
            await _repo
                .sendSignal(callId: call.id, kind: 'bye')
                .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
          } catch (error) {
            debugPrint('[call] $error');
            // الحالة تحت هي اللي بتقفل الصف فعلًا؛ bye مجرد تسريع.
          }
        }
        try {
          await _repo
              .updateStatus(callId: call.id, status: status, reason: reason)
              .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
        } catch (error) {
          debugPrint('[call] $error');
          // لو النت وقع: الحالة هتتقفل في المحاولة الجاية من الطرف التاني.
          // والشاشة اتقفلت خلاص (إلغاء متفائل)، فلازم رسالة بس.
          if (optimistic) {
            _notify('المكالمة اتقفلت عندك، بس الطلب مش اتأكد — اتأكد من النت');
          }
        }
      }

      // إحصاءات الاتصال: عدّى على relay ولا مباشر، وكام ثانية.
      if (call != null && duration.inSeconds > 0) {
        try {
          await _repo
              .saveStats(
                callId: call.id,
                usedRelay: usedRelay,
                seconds: duration.inSeconds,
                transport: usedRelay ? 'relay' : 'direct',
              )
              .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
        } catch (error) {
      debugPrint('[call] $error');
    }
      }

      try {
        await CallDiagnosticsStore.instance.add(
          diag.copyWith(
            endedAt: DateTime.now(),
            endReason: (reason == null || reason.isEmpty) ? status : reason,
          ),
        );
      } catch (error) {
      debugPrint('[call] $error');
        // التشخيص مش حرج للمكالمة
      }

      try {
        await CallKitService.instance
            .endCall(call?.id ?? '')
            .timeout(const Duration(seconds: 4)); // design-lint: ok (مهلة شبكة، مش حركة)
      } catch (error) {
      debugPrint('[call] $error');
    }
    } finally {
      await _closeChatChannel(channel);
      _endGuard.release(endKey);
      // أعلام المكالمة دي بس: إنهاء مكالمة قديمة كان بيصفّر أعلام مكالمة
      // جديدة، فرفض متأخر يعدّي على قبول لسه بيتم.
      if ((call?.id ?? '') == _endKey) {
        _accepting = false;
        _setAwaitingMediaChoice(false);
      }
    }
  }

  Future<void> _releasePeer() async {
    // بناخد ملكية الاتصال والستريمات مرة واحدة، قبل أي await: الإنهاء بقى
    // بيشتغل في الخلفية، ومكالمة جديدة ممكن تبدأ قبل ما الإغلاق يخلص.
    final pc = _pc;
    final local = _localStream;
    final remote = _remoteStream;
    final webAudio = _webRemoteAudio;
    _audioWatchdogTimer?.cancel();
    _audioWatchdogTimer = null;
    _pc = null;
    _localStream = null;
    _remoteStream = null;
    _webRemoteAudio = null;
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    if (pc != null) {
      try {
        await pc.close();
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
    if (local != null) {
      for (final track in local.getTracks()) {
        try {
          await track.stop();
        } catch (error) {
      debugPrint('[call] $error');
    }
      }
      try {
        await local.dispose();
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
    if (remote != null) {
      try {
        await remote.dispose();
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
    // عنصر الصوت اللي على الويب بيتشال مع المكالمة، وإلا الصوت يفضل شغال
    // على عنصر من غير مالك بعد ما الشاشة تقفل.
    if (webAudio != null) {
      try {
        webAudio.srcObject = null;
        await webAudio.dispose();
      } catch (error) {
        debugPrint('[call] $error');
      }
    }
    // جلسة الصوت ترجع لوضعها الطبيعي. من غير كده مسار الصوت بيفضل في وضع
    // المكالمة (communication) بعد ما الشاشة تقفل، والمايك يبان شغال
    // والتطبيقات التانية ما تقدرش تسجّل.
    try {
      final AudioSession session = await AudioSession.instance;
      await session.setActive(false);
    } catch (error) {
      debugPrint('[call] $error');
    }
    debugOnMediaReleased?.call();
  }

  /// [taken] القناة اللي الإنهاء خدها معاه؛ من غيره بناخد الحالية.
  Future<void> _closeChatChannel([RealtimeChannel? taken]) async {
    final channel = taken ?? _chatChannel;
    if (taken == null) _chatChannel = null;
    if (channel != null) {
      try {
        await _db.removeChannel(channel);
      } catch (error) {
      debugPrint('[call] $error');
    }
    }
  }

  /// الشاشة بتقفل: بنفضّي الحالة عشان مكالمة جديدة تبدأ نضيفة.
  void acknowledgeEnded() {
    if (_state.phase != CallPhase.ended) return;
    _reset();
    _emit(const CallUiState(phase: CallPhase.idle));
  }

  /// كل مؤقتات المكالمة الواحدة في مكان واحد.
  ///
  /// ليه؟ `_reset` كانت بتعدّد المؤقتات بإيديها ونسيت `_mediaChoiceTimer`،
  /// فمؤقت اختيار المايك (٣٠ ثانية) كان بيفضل شغال بعد ما الشاشة تتفك
  /// وتنادي `continueWithoutMic` على مكالمة خلصت. القايمة هنا هي المصدر
  /// الوحيد: `test/call_media_release_test.dart` بيفشل لو اتضاف مؤقت
  /// جديد ومااتحطش في واحدة من الدالتين.
  void _cancelCallTimers() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _ringTimer?.cancel();
    _ringTimer = null;
    _connectTimer?.cancel();
    _connectTimer = null;
    _turnEscalationTimer?.cancel();
    _turnEscalationTimer = null;
    _dropTimer?.cancel();
    _dropTimer = null;
    _durationTimer?.cancel();
    _durationTimer = null;
    _iceFlush?.cancel();
    _iceFlush = null;
    _usageTimer?.cancel();
    _usageTimer = null;
    _mediaChoiceTimer?.cancel();
    _mediaChoiceTimer = null;
    _audioWatchdogTimer?.cancel();
    _audioWatchdogTimer = null;
  }

  /// مؤقتات الاستماع للمكالمات الجاية: بتتقفل مع `stopListening` بس، مش مع
  /// نهاية مكالمة (وإلا التطبيق ما بقاش يسمع مكالمات جاية بعد أول مكالمة).
  void _cancelListeningTimers() {
    _bootWatchTimer?.cancel();
    _bootWatchTimer = null;
    _incomingTimer?.cancel();
    _incomingTimer = null;
  }

  void _reset() {
    _cancelCallTimers();
    _lastRelayBytes = 0;
    _mediaFailed = false;
    _accepting = false;
    _setAwaitingMediaChoice(false);
    _missingPolls = 0;
    _usingTurn = false;
    _localCandidates.clear();
    _relayInPlay = false;
    _audioWatchdogFired = false;
    _remoteAudioBytes = 0;
    _diag = const CallDiagnostics();
    _iceRetries = 0;
    _localRelayCandidates = 0;
    _remoteCandidates = 0;
    _policy = const CallIcePolicy(
      kind: CallNetworkKind.unknown,
      relayOnly: false,
    );
    _call = null;
    _lastSignalId = 0;
    _appliedSignalIds.clear();
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    _ringAcked = false;
    _ringAckSentFor = null;
    _endGuard.clear();
  }

  /// نبضة الصف: كل ٢٠ ثانية طول ما إحنا متصلين.
  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    final id = _call?.id;
    if (id == null) return;
    unawaited(_repo.heartbeat(id));
    _heartbeatTimer = Timer.periodic(
      const Duration(seconds: 20), // design-lint: ok (مهلة شبكة، مش حركة)
      (_) => unawaited(_repo.heartbeat(id)),
    );
  }

  void _setState(CallUiState next) {
    final before = _state.phase;
    _state = next;
    if (!_states.isClosed) _states.add(next);
    if (before == next.phase) return;
    // أي مرحلة بنسيبها، مؤقتاتها بتموت معاها. الرنين مبقاش له معنى بعد
    // «بيتوصل…» أو «جارية»، والاتصال مبقاش له معنى بعد النهاية.
    if (before == CallPhase.incoming && next.phase != CallPhase.incoming) {
      _ringTimer?.cancel();
      _ringTimer = null;
    }
    if ((before == CallPhase.connecting || before == CallPhase.active) &&
        next.phase != CallPhase.connecting &&
        next.phase != CallPhase.active) {
      _connectTimer?.cancel();
      _connectTimer = null;
    }
    // نغمة الرنين في مرحلتي "صادرة" و"واردة" بس، وبتقف مع أي مرحلة تانية.
    if (next.phase == CallPhase.incoming || next.phase == CallPhase.outgoing) {
      unawaited(CallRinger.instance.start(
        outgoing: next.phase == CallPhase.outgoing,
      ));
    } else {
      unawaited(CallRinger.instance.stop());
    }
  }

  void _emit(CallUiState next) => _setState(next);

  static Map<String, dynamic>? _asMap(dynamic payload) {
    if (payload is Map) return Map<String, dynamic>.from(payload);
    return null;
  }
}

