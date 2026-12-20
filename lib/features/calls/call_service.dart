import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'call_kit_service.dart';
import 'call_models.dart';
import 'call_ringer.dart';
import 'call_repository.dart';

/// مراحل شاشة المكالمة.
enum CallPhase { idle, outgoing, incoming, connecting, active, ended }

/// حالة المكالمة اللي الشاشة بتعرضها.
@immutable
class CallUiState {
  const CallUiState({
    required this.phase,
    this.callId,
    this.chatId,
    this.peerId,
    this.peerName = '',
    this.muted = false,
    this.speakerOn = false,
    this.duration = Duration.zero,
    this.note = '',
    this.canFallback = false,
  });

  final CallPhase phase;
  final String? callId;
  final String? chatId;
  final String? peerId;
  final String peerName;
  final bool muted;
  final bool speakerOn;
  final Duration duration;

  /// نص الحالة اللي تحت الاسم ("بيرن…"، "مفيش رد"، "انقطع الاتصال").
  final String note;

  /// الاتصال فشل من غير relay: نقترح رسالة صوتية بدل ما نفضل نحاول.
  final bool canFallback;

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
    bool? muted,
    bool? speakerOn,
    Duration? duration,
    String? note,
    bool? canFallback,
  }) {
    return CallUiState(
      phase: phase ?? this.phase,
      callId: callId ?? this.callId,
      chatId: chatId ?? this.chatId,
      peerId: peerId ?? this.peerId,
      peerName: peerName ?? this.peerName,
      muted: muted ?? this.muted,
      speakerOn: speakerOn ?? this.speakerOn,
      duration: duration ?? this.duration,
      note: note ?? this.note,
      canFallback: canFallback ?? this.canFallback,
    );
  }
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
  /// مش منشورة). نفس القيم اللي كانت في الكود قبل ما الدالة تتضبط.
  ///
  /// STUN عام من جوجل + TURN مجاني من Metered (openrelay) كخيار ثانوي.
  ///
  /// الـ TURN المجاني ده بيشتغل من غير حساب بس حدوده مش مضمونة وبيانات
  /// الدخول ثابتة للكل. لو المكالمات بقت بتفشل على شبكات مقفولة (شركات،
  /// بعض شبكات المحمول) الحل حساب Metered أو TURN خاص.
  static const List<Map<String, dynamic>> iceServers = <Map<String, dynamic>>[
    <String, dynamic>{'urls': 'stun:stun.l.google.com:19302'},
    <String, dynamic>{'urls': 'stun:stun1.l.google.com:19302'},
    <String, dynamic>{
      'urls': <String>[
        'turn:openrelay.metered.ca:80',
        'turn:openrelay.metered.ca:443',
        'turn:openrelay.metered.ca:443?transport=tcp',
      ],
      'username': 'openrelayproject',
      'credential': 'openrelayproject',
    },
  ];

  /// مدة الرنين قبل ما نعتبرها "مفيش رد".
  static const Duration ringTimeout = Duration(seconds: 45);

  /// لو الاتصال ما اتظبطش في المدة دي بعد القبول.
  static const Duration connectTimeout = Duration(seconds: 10);

  final CallRepository _repo = CallRepository();
  final StreamController<CallUiState> _states =
      StreamController<CallUiState>.broadcast();

  Stream<CallUiState> get states => _states.stream;

  CallUiState _state = const CallUiState(phase: CallPhase.idle);
  CallUiState get state => _state;

  SupabaseClient get _db => Supabase.instance.client;
  String? get _myUid => _db.auth.currentUser?.id;

  CallSession? _call;
  RTCPeerConnection? _pc;
  MediaStream? _localStream;
  MediaStream? _remoteStream;
  RealtimeChannel? _chatChannel;
  RealtimeChannel? _userChannel;

  /// كل معالجة إشارة بتتصف ورا اللي قبلها: الترتيب هو اللي بيمنع
  /// offer/answer/ICE إنهم يتلخبطوا.
  Future<void> _chain = Future<void>.value();
  int _lastSignalId = 0;
  bool _remoteDescriptionSet = false;
  final List<RTCIceCandidate> _pendingCandidates = <RTCIceCandidate>[];

  /// آخر iceServers جت من الدالة، ووقت الجلب والـttl بتاعها.
  List<Map<String, dynamic>> _ice = iceServers;
  DateTime? _iceFetchedAt;
  int _iceTtlSeconds = 0;

  /// مرشحينا المحليين بيتجمعوا شوية وبعدين يتكتبوا في صف واحد بدل ما كل
  /// مرشح يبقى صف إشارة لوحده (المكالمة كانت بتعمل ٣٠-٦٠ صف).
  final List<Map<String, dynamic>> _localCandidates = <Map<String, dynamic>>[];
  Timer? _iceFlush;
  bool _relayInPlay = false;

  Timer? _ringTimer;
  Timer? _connectTimer;
  Timer? _durationTimer;
  Timer? _dropTimer;
  bool _ending = false;

  // ---------------------------------------------------------------
  // الاشتراك الدائم على قناة المستخدم: منه بنعرف إن حد بيتصل بينا حتى لو
  // التطبيق مفتوح على شاشة تانية.
  // ---------------------------------------------------------------
  Future<void> listenForIncoming() async {
    final me = _myUid;
    if (me == null) return;
    if (_userChannel != null) return;
    final channel = _db.channel(
      'user:$me',
      opts: const RealtimeChannelConfig(private: true),
    );
    channel.onBroadcast(
      event: 'call_changed',
      callback: (payload) {
        final map = _asMap(payload);
        if (map == null) return;
        if ((map['callee_id'] as String?) != me) return;
        if ((map['status'] as String?) != 'ringing') return;
        final callId = map['call_id'] as String?;
        if (callId == null) return;
        unawaited(_onIncomingBroadcast(callId, map['chat_id'] as String?));
      },
    );
    channel.subscribe();
    _userChannel = channel;
  }

  /// بتتقفل وقت تسجيل الخروج.
  Future<void> stopListening() async {
    final channel = _userChannel;
    _userChannel = null;
    if (channel != null) {
      try {
        await _db.removeChannel(channel);
      } catch (_) {}
    }
  }

  // ---------------------------------------------------------------
  // مكالمة صادرة
  // ---------------------------------------------------------------
  Future<void> startCall({
    required String chatId,
    required String calleeId,
    required String peerName,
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
    _setState(CallUiState(
      phase: CallPhase.outgoing,
      chatId: chatId,
      peerId: calleeId,
      peerName: peerName,
      note: 'بيرن…',
    ));

    try {
      // الميديا الأول: لو المايك مرفوض أو WebRTC مش شغال، مايتعملش صف
      // "failed" في الداتابيز من غير داعي، والرسالة تقول السبب بالظبط.
      await _preparePeer();

      final call = await _repo.startCall(chatId: chatId, calleeId: calleeId);
      _call = call;
      _setState(_state.copyWith(callId: call.id));

      await _listenChat(chatId);

      final offer = await _pc!.createOffer();
      final tuned = RTCSessionDescription(_tuneSdp(offer.sdp ?? ''), offer.type);
      await _pc!.setLocalDescription(tuned);
      await _repo.sendSignal(
        callId: call.id,
        kind: 'offer',
        payload: <String, dynamic>{'type': tuned.type, 'sdp': tuned.sdp},
      );

      _ringTimer = Timer(ringTimeout, () {
        if (_state.phase == CallPhase.outgoing) {
          unawaited(_finish(
            status: 'missed',
            note: 'مفيش رد',
            reason: 'no_answer',
          ));
        }
      });
    } catch (error) {
      debugPrint('call start failed: $error');
      await _finish(
        status: 'failed',
        note: _startErrorMessage(error),
        reason: 'start_failed',
      );
    }
  }

  /// رسالة مفهومة للمستخدم بدل "مش قادر أبدأ" المبهة.
  ///
  /// الفحص الذري طلع إن المكالمة كانت بتفشل فورًا على الويب، والسبب مش
  /// بيبان للمستخدم. الرسالة دي بتقول السبب الحقيقي من غير ما تكشف تفاصيل
  /// تقنية زيادة.
  static String _startErrorMessage(Object error) {
    final text = error.toString().toLowerCase();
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

  // ---------------------------------------------------------------
  // مكالمة واردة
  // ---------------------------------------------------------------
  Future<void> _onIncomingBroadcast(String callId, String? chatId) async {
    if (_state.isBusy) return; // في مكالمة شغالة خلاص
    final me = _myUid;
    if (me == null) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed || call.calleeId != me) return;
      // عرض متأخر (فات expires_at) أو رنين قديم: مش بنعرضه، وصاحبه مش
      // مستني أصلًا.
      if (call.isExpired) return;
      if (DateTime.now().difference(call.startedAt).inSeconds > 60) return;
      await handleIncoming(call);
    } catch (_) {
      // أي فشل هنا معناه إننا منعرضش مكالمة — مش بنكسر حاجة
    }
  }

  /// بتستدعى من شاشة المكالمة أو من CallKit لما إشعار المكالمة الواردة يفتح.
  Future<void> handleIncoming(CallSession call, {String peerName = ''}) async {
    if (_state.isBusy) return;
    _reset();
    _call = call;
    final me = _myUid;
    final peerId = me == null ? call.callerId : call.peerOf(me);
    _setState(CallUiState(
      phase: CallPhase.incoming,
      callId: call.id,
      chatId: call.chatId,
      peerId: peerId,
      peerName: peerName,
      note: 'مكالمة صوتية واردة',
    ));
    await _listenChat(call.chatId);
    _ringTimer = Timer(ringTimeout, () {
      if (_state.phase == CallPhase.incoming) {
        unawaited(_finish(
          status: 'missed',
          note: 'مكالمة فائتة',
          reason: 'no_answer',
        ));
      }
    });
  }

  Future<void> acceptIncoming() async {
    final call = _call;
    if (call == null || _state.phase != CallPhase.incoming) return;
    _ringTimer?.cancel();
    _setState(_state.copyWith(phase: CallPhase.connecting, note: 'بيتوصل…'));
    try {
      await _repo.updateStatus(callId: call.id, status: 'accepted');
      await _preparePeer();
      // الإشارة (offer) ممكن تكون اتكتبت قبل ما نشترك: بنسحبها من الجدول.
      await _drainSignals();
      if (!_remoteDescriptionSet) {
        // لسه موصلش: بنحاول كام مرة قصيرة قبل ما نستسلم
        for (var i = 0; i < 10 && !_remoteDescriptionSet; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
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
    } catch (_) {
      await _finish(
        status: 'failed',
        note: 'الاتصال فشل',
        reason: 'accept_failed',
      );
    }
  }

  Future<void> declineIncoming() async {
    await _finish(status: 'declined', note: 'مرفوضة', reason: 'declined');
  }

  /// عرض مكالمة واردة من إشعار بوش والتطبيق في المقدمة.
  ///
  /// الحالة دي بتحصل لما قناة الريلتايم تكون واقعة: الإشعار بيسدّ المكان،
  /// وبنعرض الشاشة جوه التطبيق بدل شاشة النظام.
  Future<void> showIncomingById(String callId) async {
    if (callId.isEmpty || _state.isBusy) return;
    final me = _myUid;
    if (me == null) return;
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed || call.isExpired) return;
      if (call.calleeId != me) return;
      await handleIncoming(call);
    } catch (_) {
      // لو فشلنا نجيبه، الإشعار نفسه مش هيظهر ومش بنكسر حاجة
    }
  }

  /// قبول من إشعار CallKit (التطبيق كان مقفول أو في الخلفية).
  Future<void> acceptFromCallKit(String callId) async {
    if (callId.isEmpty) return;
    if (_call?.id != callId) {
      try {
        final call = await _repo.loadCall(callId);
        if (call == null || call.isClosed) return;
        await handleIncoming(call);
      } catch (_) {
        return;
      }
    }
    await acceptIncoming();
  }

  /// رفض من إشعار CallKit.
  Future<void> declineFromCallKit(String callId) async {
    if (callId.isEmpty) return;
    if (_call?.id == callId) {
      await declineIncoming();
      return;
    }
    try {
      final call = await _repo.loadCall(callId);
      if (call == null || call.isClosed) return;
      await _repo.updateStatus(
        callId: call.id,
        status: 'declined',
        reason: 'declined',
      );
      await _repo.sendSignal(callId: call.id, kind: 'bye');
    } catch (_) {}
  }

  /// إنهاء من أي طرف (أو إلغاء قبل الرد).
  Future<void> hangUp() async {
    final phase = _state.phase;
    final status = switch (phase) {
      CallPhase.outgoing => 'ended',
      CallPhase.incoming => 'declined',
      _ => 'ended',
    };
    await _finish(
      status: status,
      note: phase == CallPhase.outgoing ? 'اتلغت' : 'انتهت المكالمة',
      reason: 'hangup',
    );
  }

  // ---------------------------------------------------------------
  // أزرار المكالمة
  // ---------------------------------------------------------------
  void toggleMute() {
    final stream = _localStream;
    if (stream == null) return;
    // مفيش تراك صوت فعلي؟ الزرار ما يغيّرش شكله (كان بيكدب على المستخدم).
    if (stream.getAudioTracks().isEmpty) return;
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
    try {
      await Helper.setSpeakerphoneOn(next);
    } catch (_) {
      // فشل التحويل: ما نغيّرش حالة الزرار عشان ما نكدبش على المستخدم
      return;
    }
    _setState(_state.copyWith(speakerOn: next));
  }

  // ---------------------------------------------------------------
  // Peer connection
  // ---------------------------------------------------------------
  /// بترجّع iceServers من Edge Function `ice-servers`، وبتستخدم الكاش
  /// لحد ما الـttl يخلص. أي فشل (شبكة، صلاحية، دالة مش منشورة) بيرجّع
  /// القائمة الاحتياطية المكتوبة في الكود.
  Future<List<Map<String, dynamic>>> _resolveIceServers() async {
    final fetchedAt = _iceFetchedAt;
    if (fetchedAt != null &&
        _iceTtlSeconds > 0 &&
        DateTime.now().difference(fetchedAt).inSeconds < _iceTtlSeconds - 60) {
      return _ice;
    }
    try {
      final response = await _db.functions.invoke('ice-servers');
      final data = response.data;
      if (data is Map) {
        final servers = normalizeIceServers(data['ice_servers']);
        if (servers.isNotEmpty) {
          _ice = servers;
          _iceFetchedAt = DateTime.now();
          _iceTtlSeconds = (data['ttl_seconds'] as num?)?.toInt() ?? 3600;
          return servers;
        }
      }
    } catch (error) {
      debugPrint('ice-servers call failed: $error');
    }
    return iceServers;
  }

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

  Future<void> _preparePeer() async {
    if (_pc != null) return;
    final stream = await navigator.mediaDevices.getUserMedia(<String, dynamic>{
      'audio': <String, dynamic>{
        'echoCancellation': true,
        'noiseSuppression': true,
        'autoGainControl': true,
      },
      'video': false,
    });
    // المتصفح ممكن يرجع ستريم من غير أي تراك صوت (إذن مرفوض/مفيش جهاز)،
    // ولو كملنا كده المكالمة هتبقى صامتة من غير ما حد يعرف.
    if (stream.getAudioTracks().isEmpty) {
      try {
        await stream.dispose();
      } catch (_) {}
      throw StateError('no_audio_track');
    }
    _localStream = stream;

    final servers = await _resolveIceServers();
    final pc = await createPeerConnection(<String, dynamic>{
      'iceServers': servers,
      'sdpSemantics': 'unified-plan',
      'bundlePolicy': 'max-bundle',
      'rtcpMuxPolicy': 'require',
    });

    for (final track in _localStream!.getAudioTracks()) {
      await pc.addTrack(track, _localStream!);
    }

    pc.onIceCandidate = (candidate) {
      if (candidate.candidate == null) return;
      if (candidate.candidate!.contains('typ relay')) _relayInPlay = true;
      _localCandidates.add(<String, dynamic>{
        'candidate': candidate.candidate,
        'sdpMid': candidate.sdpMid,
        'sdpMLineIndex': candidate.sdpMLineIndex,
      });
      // بنستنى ٣٠٠ مللي (أو اكتمال الجمع) وبنبعتهم مرة واحدة.
      _iceFlush?.cancel();
      _iceFlush = Timer(const Duration(milliseconds: 300), () {
        unawaited(_flushLocalCandidates());
      });
    };

    pc.onTrack = (event) {
      // صوت بس: مش محتاجين نعرض تراك، بس بنحتفظ بالستريم عشان نعرف
      // إن الصوت وصل فعلًا (وبيتقفل مع المكالمة).
      if (event.streams.isNotEmpty) {
        _remoteStream = event.streams.first;
      }
    };

    pc.onConnectionState = (state) {
      if (state == RTCPeerConnectionState.RTCPeerConnectionStateConnected) {
        _connectTimer?.cancel();
        _dropTimer?.cancel();
        _markActive();
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        unawaited(_finish(
          status: 'failed',
          note: 'الاتصال فشل',
          reason: 'ice_failed',
        ));
      } else if (state ==
          RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
        // انقطاع مؤقت: بنستنى شوية قبل ما نقفل، ممكن يرجع.
        _dropTimer?.cancel();
        _dropTimer = Timer(const Duration(seconds: 15), () {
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

  void _startConnectTimer() {
    _connectTimer?.cancel();
    _connectTimer = Timer(connectTimeout, () {
      if (_state.phase == CallPhase.connecting) {
        unawaited(_finish(
          status: 'failed',
          note: _relayInPlay
              ? 'الاتصال فشل — جرّب تاني'
              : 'مفيش اتصال مباشر — جرّب شبكة تانية',
          reason: 'connect_timeout',
          canFallback: true,
        ));
      }
    });
  }

  /// بنسيب شوية وقت للجمع، وبعدين بنكتب مرشحينا في صف واحد.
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
    } catch (_) {
      // الشبكة وقعت: اللي بعده هيحاول
    }
  }

  /// تحديد بت ريت الصوت في SDP.
  ///
  /// ب=AS:28 يعني ٢٨ كيلوبت/ثانية للسطر كله، و maxaveragebitrate=24000
  /// لترميز Opus. من غير السطرين، Opus بياخد ~٣٢-٤٠ كيلوبت/ثانية وبياكل
  /// من باقة TURN المجانية بسرعة.
  static String _tuneSdp(String sdp) {
    if (sdp.isEmpty) return sdp;
    var out = sdp;
    if (!out.contains('b=AS:28')) {
      out = out.replaceFirstMapped(
        RegExp(r'(m=audio[^\r\n]*\r?\n)'),
        (match) => '${match[1]}b=AS:28\r\n',
      );
    }
    if (out.contains('maxaveragebitrate=')) {
      out = out.replaceAll(
        RegExp(r'maxaveragebitrate=\d+'),
        'maxaveragebitrate=24000',
      );
    } else {
      out = out.replaceFirstMapped(
        RegExp(r'(a=fmtp:\d+ [^\r\n]*)'),
        (match) => '${match[1]};maxaveragebitrate=24000',
      );
    }
    return out;
  }

  void _markActive() {
    if (_state.phase == CallPhase.active) return;
    _setState(_state.copyWith(phase: CallPhase.active, note: ''));
    _durationTimer?.cancel();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _setState(_state.copyWith(
        duration: _state.duration + const Duration(seconds: 1),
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
            if (map['call_id'] != _call?.id) return;
            if (map['from_user'] == _myUid) return;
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
    _chain = _chain.then((_) => task()).catchError((Object _) {});
  }

  Future<void> _onRemoteStatus(CallStatus status) async {
    final call = _call;
    if (call == null) return;
    switch (status) {
      case CallStatus.accepted:
        // المتصل: الطرف التاني رد، بنستنى الـ answer والاتصال
        if (_state.phase == CallPhase.outgoing) {
          _ringTimer?.cancel();
          _setState(_state.copyWith(phase: CallPhase.connecting, note: 'بيتوصل…'));
          _startConnectTimer();
        }
        break;
      case CallStatus.declined:
        await _finish(status: 'declined', note: 'مرفوضة', reason: 'declined');
        break;
      case CallStatus.missed:
        await _finish(status: 'missed', note: 'مفيش رد', reason: 'no_answer');
        break;
      case CallStatus.failed:
        await _finish(status: 'failed', note: 'الاتصال فشل', reason: 'failed');
        break;
      case CallStatus.ended:
        if (_state.phase != CallPhase.ended) {
          await _finish(status: 'ended', note: 'انتهت المكالمة', reason: 'ended');
        }
        break;
      case CallStatus.ringing:
        break;
    }
  }

  Future<void> _drainSignals() async {
    final call = _call;
    if (call == null) return;
    final rows = await _repo.fetchSignals(call.id, afterId: _lastSignalId);
    for (final row in rows) {
      if (row.id > _lastSignalId) _lastSignalId = row.id;
      if (row.fromUser == _myUid) continue;
      await _applySignal(row);
    }
  }

  Future<void> _applySignal(CallSignalRow row) async {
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
          final ice = RTCIceCandidate(
            candidate,
            item['sdpMid'] as String?,
            (item['sdpMLineIndex'] as num?)?.toInt(),
          );
          if (_remoteDescriptionSet) {
            try {
              await pc.addCandidate(ice);
            } catch (_) {}
          } else {
            _pendingCandidates.add(ice);
          }
        }
        break;
      case 'bye':
        if (_state.phase != CallPhase.ended) {
          await _finish(status: 'ended', note: 'انتهت المكالمة', reason: 'bye');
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
      } catch (_) {}
    }
    _pendingCandidates.clear();
  }

  // ---------------------------------------------------------------
  // الإنهاء والتنظيف
  // ---------------------------------------------------------------
  Future<void> _finish({
    required String status,
    required String note,
    String? reason,
    bool canFallback = false,
  }) async {
    if (_ending) return;
    _ending = true;
    final call = _call;
    final wasConnected = _state.phase == CallPhase.active;

    _ringTimer?.cancel();
    _connectTimer?.cancel();
    _dropTimer?.cancel();
    _durationTimer?.cancel();

    if (call != null && !call.isClosed) {
      try {
        if (wasConnected || status == 'ended') {
          await _repo.sendSignal(callId: call.id, kind: 'bye');
        }
        await _repo.updateStatus(
          callId: call.id,
          status: status,
          reason: reason,
        );
      } catch (_) {
        // لو النت وقع: الحالة هتتقفل في المحاولة الجاية من الطرف التاني
      }
    }

    // إحصاءات الاتصال: عدّى على relay ولا مباشر، وكام ثانية.
    if (call != null && _state.duration.inSeconds > 0) {
      await _repo.saveStats(
        callId: call.id,
        usedRelay: _relayInPlay,
        seconds: _state.duration.inSeconds,
        transport: _relayInPlay ? 'relay' : 'direct',
      );
    }

    await CallKitService.instance.endCall(call?.id ?? '');

    await _releasePeer();
    await _closeChatChannel();

    _setState(CallUiState(
      phase: CallPhase.ended,
      callId: call?.id,
      chatId: call?.chatId,
      peerId: _state.peerId,
      peerName: _state.peerName,
      note: note,
      duration: _state.duration,
      canFallback: canFallback,
    ));
    _ending = false;
  }

  Future<void> _releasePeer() async {
    final pc = _pc;
    _pc = null;
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    if (pc != null) {
      try {
        await pc.close();
      } catch (_) {}
    }
    final local = _localStream;
    _localStream = null;
    if (local != null) {
      for (final track in local.getTracks()) {
        try {
          await track.stop();
        } catch (_) {}
      }
      try {
        await local.dispose();
      } catch (_) {}
    }
    final remote = _remoteStream;
    _remoteStream = null;
    if (remote != null) {
      try {
        await remote.dispose();
      } catch (_) {}
    }
  }

  Future<void> _closeChatChannel() async {
    final channel = _chatChannel;
    _chatChannel = null;
    if (channel != null) {
      try {
        await _db.removeChannel(channel);
      } catch (_) {}
    }
  }

  /// الشاشة بتقفل: بنفضّي الحالة عشان مكالمة جديدة تبدأ نضيفة.
  void acknowledgeEnded() {
    if (_state.phase != CallPhase.ended) return;
    _reset();
    _emit(const CallUiState(phase: CallPhase.idle));
  }

  void _reset() {
    _ringTimer?.cancel();
    _connectTimer?.cancel();
    _dropTimer?.cancel();
    _durationTimer?.cancel();
    _ringTimer = null;
    _connectTimer = null;
    _dropTimer = null;
    _durationTimer = null;
    _iceFlush?.cancel();
    _iceFlush = null;
    _localCandidates.clear();
    _relayInPlay = false;
    _call = null;
    _lastSignalId = 0;
    _remoteDescriptionSet = false;
    _pendingCandidates.clear();
    _ending = false;
  }

  void _setState(CallUiState next) {
    final before = _state.phase;
    _state = next;
    if (!_states.isClosed) _states.add(next);
    if (before == next.phase) return;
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
