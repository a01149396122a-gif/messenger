import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'call_network.dart';
import '../../design/numerals.dart';

/// تشخيص مكالمة واحدة: وقت كل مرحلة + نوع مسار الاتصال + أرقام الشبكة.
///
/// ليه: من غير الأرقام دي أي كلام عن «المكالمة بطيئة» أو «بتفشل على بيانات
/// الموبايل» رأي مش قياس. الأرقام هنا هي اللي بتقول السبب: هل عدّى على
/// السيرفر الوسيط ولا لأ، والرنين خد كام ثانية، وفقد الباكت أد إيه.
@immutable
class CallDiagnostics {
  const CallDiagnostics({
    this.callId = '',
    this.networkKind,
    this.relayOnly = false,
    this.startedAt,
    this.offerSentAt,
    this.answerReceivedAt,
    this.iceConnectedAt,
    this.endedAt,
    this.iceRetries = 0,
    this.candidatePairType = '',
    this.localCandidateType = '',
    this.remoteCandidateType = '',
    this.rttMs = 0,
    this.jitterMs = 0,
    this.lossPercent = 0,
    this.audioBytes = 0,
    this.endReason = '',
    this.turnServers = 0,
    this.iceSource = '',
    this.iceHttpStatus = 0,
    this.iceError = '',
    this.localRelayCandidates = 0,
    this.remoteCandidates = 0,
    this.remoteAudioSilent = false,
  });

  final String callId;
  final CallNetworkKind? networkKind;
  final bool relayOnly;
  final DateTime? startedAt;
  final DateTime? offerSentAt;
  final DateTime? answerReceivedAt;
  final DateTime? iceConnectedAt;
  final DateTime? endedAt;
  final int iceRetries;

  /// 'relay' / 'host' / 'srflx' / 'prflx' — نوع الزوج اللي الاتصال اختاره.
  final String candidatePairType;
  final String localCandidateType;
  final String remoteCandidateType;
  final double rttMs;
  final double jitterMs;
  final double lossPercent;
  final int audioBytes;
  final String endReason;

  /// عدد سيرفرات TURN اللي التطبيق شافها، ومن فين جت.
  /// [iceSource]: 'function' (من ice-servers) أو 'fallback' (المكتوب في الكود).
  final int turnServers;
  final String iceSource;

  /// نتيجة نداء ice-servers لو فشل: كود HTTP ورسالة قصيرة.
  final int iceHttpStatus;
  final String iceError;

  /// عدد مرشحات relay اللي اتجمعت محليًا (صفر = TURN مش بيرد من الشبكة دي)
  /// وعدد مرشحات الطرف التاني (صفر = الإشارات ما وصلتش).
  final int localRelayCandidates;
  final int remoteCandidates;

  /// الاتصال تم بس مفيش صوت واصل من الطرف التاني (ولا بايت داخلي).
  /// أعلى فرق عن «الاتصال فشل»: الشاشة كانت بتقول «جارية» والاتنين ساكتين.
  final bool remoteAudioSilent;

  /// عدّى على السيرفر الوسيط فعلًا؟
  bool get usedRelay =>
      candidatePairType == 'relay' ||
      localCandidateType == 'relay' ||
      remoteCandidateType == 'relay';

  /// من أول ما المكالمة بدأت لحد ما الاتصال قام (ملي ثانية).
  int? get connectMs => _msBetween(startedAt, iceConnectedAt);

  /// وقت الرنين: من بداية المكالمة لحد ما الطرف التاني رد.
  int? get ringMs => _msBetween(startedAt, answerReceivedAt);

  /// من الـoffer لحد الـanswer (زمن الإشارات نفسه).
  int? get signalMs => _msBetween(offerSentAt, answerReceivedAt);

  static int? _msBetween(DateTime? from, DateTime? to) {
    if (from == null || to == null) return null;
    return to.difference(from).inMilliseconds;
  }

  CallDiagnostics copyWith({
    String? callId,
    CallNetworkKind? networkKind,
    bool? relayOnly,
    DateTime? startedAt,
    DateTime? offerSentAt,
    DateTime? answerReceivedAt,
    DateTime? iceConnectedAt,
    DateTime? endedAt,
    int? iceRetries,
    String? candidatePairType,
    String? localCandidateType,
    String? remoteCandidateType,
    double? rttMs,
    double? jitterMs,
    double? lossPercent,
    int? audioBytes,
    String? endReason,
    int? turnServers,
    String? iceSource,
    int? iceHttpStatus,
    String? iceError,
    int? localRelayCandidates,
    int? remoteCandidates,
    bool? remoteAudioSilent,
  }) {
    return CallDiagnostics(
      callId: callId ?? this.callId,
      networkKind: networkKind ?? this.networkKind,
      relayOnly: relayOnly ?? this.relayOnly,
      startedAt: startedAt ?? this.startedAt,
      offerSentAt: offerSentAt ?? this.offerSentAt,
      answerReceivedAt: answerReceivedAt ?? this.answerReceivedAt,
      iceConnectedAt: iceConnectedAt ?? this.iceConnectedAt,
      endedAt: endedAt ?? this.endedAt,
      iceRetries: iceRetries ?? this.iceRetries,
      candidatePairType: candidatePairType ?? this.candidatePairType,
      localCandidateType: localCandidateType ?? this.localCandidateType,
      remoteCandidateType: remoteCandidateType ?? this.remoteCandidateType,
      rttMs: rttMs ?? this.rttMs,
      jitterMs: jitterMs ?? this.jitterMs,
      lossPercent: lossPercent ?? this.lossPercent,
      audioBytes: audioBytes ?? this.audioBytes,
      endReason: endReason ?? this.endReason,
      turnServers: turnServers ?? this.turnServers,
      iceSource: iceSource ?? this.iceSource,
      iceHttpStatus: iceHttpStatus ?? this.iceHttpStatus,
      iceError: iceError ?? this.iceError,
      localRelayCandidates: localRelayCandidates ?? this.localRelayCandidates,
      remoteCandidates: remoteCandidates ?? this.remoteCandidates,
      remoteAudioSilent: remoteAudioSilent ?? this.remoteAudioSilent,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'call_id': callId,
        'network': networkKind?.name,
        'relay_only': relayOnly,
        'started_at': startedAt?.toUtc().toIso8601String(),
        'offer_sent_at': offerSentAt?.toUtc().toIso8601String(),
        'answer_at': answerReceivedAt?.toUtc().toIso8601String(),
        'ice_at': iceConnectedAt?.toUtc().toIso8601String(),
        'ended_at': endedAt?.toUtc().toIso8601String(),
        'ice_retries': iceRetries,
        'pair': candidatePairType,
        'local': localCandidateType,
        'remote': remoteCandidateType,
        'rtt_ms': rttMs,
        'jitter_ms': jitterMs,
        'loss': lossPercent,
        'bytes': audioBytes,
        'end_reason': endReason,
        'turn_servers': turnServers,
        'ice_source': iceSource,
        'ice_status': iceHttpStatus,
        'ice_error': iceError,
        'relay_local': localRelayCandidates,
        'remote_cand': remoteCandidates,
        'remote_audio_silent': remoteAudioSilent,
      };

  static CallNetworkKind? _kindFromName(Object? name) {
    for (final kind in CallNetworkKind.values) {
      if (kind.name == name) return kind;
    }
    return null;
  }

  static CallDiagnostics fromJson(Map<String, dynamic> map) {
    DateTime? at(Object? value) =>
        value is String && value.isNotEmpty ? DateTime.tryParse(value)?.toLocal() : null;
    double num2(Object? value) => value is num ? value.toDouble() : 0;
    final network = map['network'];
    return CallDiagnostics(
      callId: (map['call_id'] as String?) ?? '',
      networkKind: _kindFromName(network),
      relayOnly: map['relay_only'] == true,
      startedAt: at(map['started_at']),
      offerSentAt: at(map['offer_sent_at']),
      answerReceivedAt: at(map['answer_at']),
      iceConnectedAt: at(map['ice_at']),
      endedAt: at(map['ended_at']),
      iceRetries: (map['ice_retries'] as num?)?.toInt() ?? 0,
      candidatePairType: (map['pair'] as String?) ?? '',
      localCandidateType: (map['local'] as String?) ?? '',
      remoteCandidateType: (map['remote'] as String?) ?? '',
      rttMs: num2(map['rtt_ms']),
      jitterMs: num2(map['jitter_ms']),
      lossPercent: num2(map['loss']),
      audioBytes: (map['bytes'] as num?)?.toInt() ?? 0,
      endReason: (map['end_reason'] as String?) ?? '',
      turnServers: (map['turn_servers'] as num?)?.toInt() ?? 0,
      iceSource: (map['ice_source'] as String?) ?? '',
      iceHttpStatus: (map['ice_status'] as num?)?.toInt() ?? 0,
      iceError: (map['ice_error'] as String?) ?? '',
      localRelayCandidates: (map['relay_local'] as num?)?.toInt() ?? 0,
      remoteCandidates: (map['remote_cand'] as num?)?.toInt() ?? 0,
      remoteAudioSilent: map['remote_audio_silent'] == true,
    );
  }

  /// المسار بكلام واضح: سيرفر وسيط ولا اتصال مباشر.
  String get pathLabelAr {
    if (candidatePairType.isEmpty &&
        localCandidateType.isEmpty &&
        remoteCandidateType.isEmpty) {
      return 'المسار مش معروف';
    }
    return usedRelay ? 'سيرفر وسيط (relay)' : 'اتصال مباشر (direct)';
  }

  /// المكالمة فشلت؟ (النهاية الطبيعية مش فشل)
  bool get failed => const <String>{
        'ice_failed',
        'connect_timeout',
        'mic_failed',
        'start_failed',
        'failed',
        'disconnected',
        'stale',
      }.contains(endReason);

  /// لو الاتصال فشل: أقرب سبب من الأدلة اللي عندنا، مش تخمين.
  ///
  /// الترتيب مقصود: مفيش سيرفر وسيط خالص → مشكلة إعداد/صلاحية؛ فيه سيرفر
  /// بس مفيش مرشح relay محلي → الشبكة بتمنع TURN؛ فيه مرشح محلي بس مفيش
  /// مرشحات من الطرف التاني → الإشارات هي اللي ما وصلتش.
  String get failureHintAr {
    if (!failed) return '';
    if (turnServers == 0) {
      final why = iceHttpStatus > 0
          ? 'نداء ice-servers رجّع $iceHttpStatus${iceError.isEmpty ? '' : ' ($iceError)'}'
          : 'نداء ice-servers فشل';
      return 'مفيش سيرفر وسيط متاح للتطبيق: $why';
    }
    if (localRelayCandidates == 0) {
      return 'السيرفر الوسيط متاح بس ما رجّعش أي مسار من الشبكة دي (TURN محجوب أو مش بيسمح)';
    }
    if (remoteCandidates == 0) {
      return answerReceivedAt == null
          ? 'مفيش answer من الطرف التاني (الإشارات ما وصلتش)'
          : 'الطرف التاني بعت answer بس مفيش مرشحات منه (الإشارات ناقصة)';
    }
    return 'المسارات موجودة على الطرفين والاتصال فشل (شبكة أو حجب في النص)';
  }

  /// سبب النهاية بجملة مفهومة بدل كود.
  String get reasonAr => switch (endReason) {
        'ice_failed' => 'فشل تجهيز مسار الاتصال (ICE)',
        'connect_timeout' => 'انتهت مهلة الاتصال قبل ما المسار يجهز',
        'no_answer' => 'محدش رد قبل نهاية الرنين',
        'mic_failed' => 'المايك فشل',
        'start_failed' => 'المكالمة ما بدأتش',
        'failed' => 'المكالمة فشلت',
        'disconnected' => 'الاتصال انقطع',
        'stale' => 'الطرف التاني اختفى (النبضة وقفت)',
        'declined' => 'الطرف التاني رفض',
        'canceled' => 'المستخدم لغى المكالمة',
        'busy' => 'الطرف التاني كان مشغول',
        'hangup' => 'انتهت المكالمة',
        'ended' => 'انتهت المكالمة',
        'bye' => 'الطرف التاني قفل',
        '' => 'مفيش بيانات نهاية',
        _ => endReason,
      };

  /// السطور اللي بتتعرض في شاشة التشخيص.
  ///
  /// كل الأرقام بتمر على `Ar` عشان تطلع عربية-هندية زي باقي الشاشات، وكل
  /// قيمة رقمية بتتحط جوه عزل اتجاه (LRI…PDI). من غير العزل ده علامة النسبة
  /// والعدادات بتتقلب في السطر العربي: «٠.٤%» تطلع «%٤.٠».
  List<String> get linesAr {
    String iso(String value) => '\u2066$value\u2069';
    String ms(int? value) => value == null
        ? '—'
        : '${iso(Ar.digits((value / 1000).toStringAsFixed(1)))} ث';
    final pair = candidatePairType.isEmpty ? '—' : candidatePairType;
    final network = switch (networkKind ?? CallNetworkKind.unknown) {
      CallNetworkKind.cellular => 'بيانات موبايل',
      CallNetworkKind.wifi => 'واي فاي',
      CallNetworkKind.unknown => 'غير معروفة',
    };
    return <String>[
      'الشبكة: $network${relayOnly ? ' (سيرفر وسيط إجباري)' : ''}',
      'مسار الاتصال: $pair'
          '${localCandidateType.isEmpty ? '' : ' (محلي: $localCandidateType، بعيد: ${remoteCandidateType.isEmpty ? '—' : remoteCandidateType})'}',
      'وقت الاتصال: ${ms(connectMs)}',
      'وقت الرنين: ${ms(ringMs)}',
      'زمن الإشارات (offer→answer): ${ms(signalMs)}',
      'زمن الذهاب والعودة: ${iso(Ar.digits(rttMs.round().toString()))} مللي',
      'التذبذب (jitter): ${iso(Ar.digits(jitterMs.round().toString()))} مللي',
      'فقد الباكت: ${iso('${Ar.digits(lossPercent.toStringAsFixed(1))}٪')}',
      'محاولات إعادة ICE: ${iso(Ar.digits('$iceRetries'))}',
      'سيرفرات الوسيط: ${iso(Ar.digits('$turnServers'))}'
          '${iceSource == 'function' ? ' (من الدالة)' : iceSource == 'fallback' ? ' (احتياطي مكتوب في الكود)' : ''}',
      'مرشحات relay محلية: ${iso(Ar.digits('$localRelayCandidates'))}',
      'مرشحات من الطرف التاني: ${iso(Ar.digits('$remoteCandidates'))}',
      if (endReason.isNotEmpty) 'سبب النهاية: $endReason',
    ];
  }
}

/// آخر المكالمات المشخّصة (أحدث ٥) في التخزين المحلي.
class CallDiagnosticsStore {
  CallDiagnosticsStore._();

  static final CallDiagnosticsStore instance = CallDiagnosticsStore._();

  static const String _key = 'call_diagnostics_v1';
  static const int _keep = 5;

  final ValueNotifier<List<CallDiagnostics>> entries =
      ValueNotifier<List<CallDiagnostics>>(<CallDiagnostics>[]);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      entries.value = decoded
          .whereType<Map>()
          .map((item) => CallDiagnostics.fromJson(Map<String, dynamic>.from(item)))
          .toList();
    } catch (_) {
      // بيانات قديمة/تالفة: بنبدأ من الأول
    }
  }

  Future<void> add(CallDiagnostics item) async {
    final list = <CallDiagnostics>[item, ...entries.value];
    entries.value = list.take(_keep).toList();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(entries.value.map((e) => e.toJson()).toList()),
      );
    } catch (_) {
      // الحفظ مش حرج
    }
  }
}
