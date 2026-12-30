import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/network_status.dart';
import '../../data/permission_service.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/tokens.dart';
import '../../theme/call_tokens.dart';
import '../../design/widgets/design.dart';
import '../common/user_avatar.dart';
import '../permissions/permission_prompt.dart';
import 'call_dialpad.dart';
import 'call_navigator.dart';
import 'call_service.dart';
import '../../design/numerals.dart';

/// شاشة المكالمة: صادرة / واردة / جارية / انتهت.
///
/// [CallScreen] بتربط الشاشة بالخدمة، و[CallView] هي الواجهة نفسها (بتاخد
/// الحالة والزرار كمعاملات) عشان تتختبر وتتصوّر من غير جهاز.
///
/// ملاحظة خط مهمة: مفيش أي `fontFamily` مكتوب هنا. الخط بييجي من ثيم
/// التطبيق، فلو الثيم اتغيّر لخط النظام الشاشة بتتغير معاه من غير أي تعديل.
/// هل إذن المايك مطلوب في المرحلة دي من المكالمة؟
///
/// `outgoing`: المستخدم دوس «اتصال» — بنطلب الإذن قبل ما الصوت يبدأ.
/// `connecting`: الطرف التاني رد (أو المكالمة اتقبلت من إشعار) — الصوت بيبدأ هنا.
/// `incoming`: لسه بيرن؛ ممنوع نحط حوار إذن على شاشة رنين.
bool micNeededAt(CallPhase phase) =>
    phase == CallPhase.outgoing || phase == CallPhase.connecting;

class CallScreen extends StatefulWidget {
  const CallScreen({super.key});

  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  late CallUiState _state;
  StreamSubscription<CallUiState>? _sub;
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _state = CallService.instance.state;
    _sub = CallService.instance.states.listen(_onState);
    // حالة الشبكة: الشاشة بتقول «بيحاول يعيد الاتصال» لما النت يقطع.
    NetworkStatus.instance.start();
    // ممكن الشاشة تتفتح على مكالمة اتقبلت من إشعار النظام.
    _maybeVerifyMic(_state);
  }

  /// المكالمة اللي اتأكدنا لإذن المايك فيها (مرة واحدة لكل مكالمة).
  String? _micVerifiedFor;

  /// طلب إذن المايك في أول لحظة المكالمة بتحتاجه فعلًا.
  ///
  /// قبل كده الطلب كان بيحصل في `initState` بس لو الشاشة فتحت والمرحلة
  /// `connecting` ساعتها. المكالمة الصادرة بتفتح على `outgoing` والواردة
  /// على `incoming`، ففي الحالتين الطبيعيتين الطلب **مكانش بيحصل أبدًا**:
  /// `getUserMedia` كان بيفشل، والمستخدم يشوف «الميكروفون مش شغال» وزرار
  /// «جرّب المايك تاني» بيعيد المحاولة من غير ما يطلب الإذن — يعني ماكانش
  /// فيه طريق للصوت غير إعدادات النظام بإيد المستخدم.
  void _maybeVerifyMic(CallUiState state) {
    if (!micNeededAt(state.phase)) return;
    final id = state.callId;
    // مفيش رقم مكالمة لسه: الخدمة نفسها بتاخد إذن المايك في اللحظة دي
    // (`_acquireMic` قبل ما الصف يتكتب). لو طلبنا هنا كمان، بيطلع
    // حوارين ورا بعض — والتاني بيسيب الأول ظاهر فزرار «تمام» بيبان مش شغال.
    if (id == null || id.isEmpty) return;
    if (_micVerifiedFor == id) return;
    _micVerifiedFor = id;
    unawaited(_verifyMicForOngoing());
  }

  @override
  void dispose() {
    _sub?.cancel();
    _closeTimer?.cancel();
    // الشاشة بتتفك ومفيش واجهة تاني: لو المكالمة لسه شغالة لازم تتقفل.
    //
    // من غير كده أي خروج من الشاشة من غير دوسة «إنهاء» (زر الرجوع، تنقّل،
    // استبدال الـroute) بيسيب المكالمة شغالة والمايك مفتوح من غير أي طريقة
    // للمستخدم يقفله. `hangUp` آمنة تتكرر (`_endGuard`)، فلو الزرار كان
    // اتداس قبلها مش بيحصل حاجة.
    const Set<CallPhase> live = <CallPhase>{
      CallPhase.incoming,
      CallPhase.outgoing,
      CallPhase.connecting,
      CallPhase.connected,
    };
    if (live.contains(_state.phase)) {
      unawaited(CallService.instance.hangUp());
    }
    super.dispose();
  }

  /// بتتأكد من إذن الميكروفون وبترجّع هل نقدر نكمل ولا لأ.
  ///
  /// قبل كده كانت بتبلع النتيجة، فالمستخدم يرفض الميكروفون والمكالمة تتقبل
  /// والطرف التاني يسمع سكوت. دلوقتي مفيش قبول من غير إذن.
  /// مكالمة اتقبلت من إشعار النظام: لو الميكروفون مرفوض بنقفل بدل سكوت.
  Future<void> _verifyMicForOngoing() async {
    final allowed = await _ensureMic();
    // المايك مرفوض مش سبب نقفل المكالمة: بنكمّل سماع بس.
    if (!allowed) await CallService.instance.continueWithoutMic();
  }

  Future<bool> _ensureMic() async {
    if (!mounted) return false;
    try {
      final outcome = await askForPermission(context, AppPermission.microphone);
      switch (outcome) {
        case PermissionOutcome.granted:
          return true;
        case PermissionOutcome.unsupported:
          // منصة مفيهاش قناة أذونات (الويب): المتصفح بيطلب الإذن بنفسه
          // وقت getUserMedia، فبنكمل.
          return true;
        case PermissionOutcome.denied:
          if (mounted) _showMicBlocked(canOpenSettings: false);
          return false;
        case PermissionOutcome.blocked:
          if (mounted) _showMicBlocked(canOpenSettings: true);
          return false;
      }
    } catch (_) {
      // قناة الأذونات مش موجودة (الويب) — نكمل والمتصفح يطلب بنفسه
      return true;
    }
  }

  /// «جرّب المايك تاني» بيطلب الإذن الأول لو لسه مرفوض.
  ///
  /// قبل كده كان بيعيد المحاولة على طول: لو الإذن مرفوض أو ما اتطلبش،
  /// المحاولة بتفشل بنفس الشكل كل مرة والزرار بيبقى مالوش فايدة.
  Future<void> _retryMediaWithPermission() async {
    final allowed = await _ensureMic();
    if (!allowed) return;
    await CallService.instance.retryMedia();
  }

  void _showMicBlocked({required bool canOpenSettings}) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.showSnackBar(SnackBar(
      content: const Text('الميكروفون مرفوض — لازم تسمح بيه عشان المكالمة تشتغل'),
      action: canOpenSettings
          ? SnackBarAction(
              label: 'الإعدادات',
              onPressed: () => unawaited(_openSettings()),
            )
          : null,
    ));
  }

  Future<void> _openSettings() async {
    try {
      await PermissionService.instance.openSettings();
    } catch (_) {
      // الويب مفيش إعدادات تطبيق — المستخدم يفتحها من المتصفح
    }
  }

  void _onState(CallUiState state) {
    if (!mounted) return;
    setState(() => _state = state);
    // الانتقال لـ«بيتوصل»: هنا بالظبط الصوت بيبدأ، فدي اللحظة اللي إذن
    // المايك لازم يكون فيها متأكد.
    _maybeVerifyMic(state);
    if (state.phase != CallPhase.ended) {
      // مكالمة جديدة (إعادة محاولة) أو رجوع لمرحلة شغالة: مفيش قفل تلقائي.
      _closeTimer?.cancel();
      _closeTimer = null;
      return;
    }
    // المستخدم لغى/أنهى بنفسه: الشاشة تقفل في نفس اللحظة، مفيش مهلة
    // ثانيتين.
    if (state.closeNow) {
      _close();
      return;
    }
    _closeTimer?.cancel();
    // فيه قرار للمستخدم (جرّب تاني/إعدادات/رسالة صوتية)؟ ما ينفعش نقفلها
    // لوحدنا. شاشة الانتهاء العادية بس هي اللي بتقفل بعد ثانيتين.
    if (state.offersAction) return;
    _closeTimer = Timer(const Duration(seconds: 2), _close); // design-lint: ok (مؤقت أو مهلة، مش حركة)
  }

  /// بتقفل شاشة المكالمة وترجّع المستخدم لمكانه.
  void _close() {
    _closeTimer?.cancel();
    _closeTimer = null;
    // acknowledgeEnded بترجّع الخدمة لـidle، والـCallScreenHost بيشيل
    // الشاشة من الـnavigator لما يوصل idle.
    CallService.instance.acknowledgeEnded();
    // شبكة أمان: لو الحاضنة ما شالتش الشاشة (مرجعها ضاع، أو الخدمة كانت
    // في مرحلة مش `ended` فـacknowledgeEnded رجعت من غير حاجة) الزرار
    // بيبان ميّت والشاشة بتفضل فوق المحادثة. الشاشة بتشيل نفسها.
    dismissCallScreen(ModalRoute.of(context));
  }

  Future<void> _accept() async {
    // إذن المايك مش شرط للقبول، وممنوع يتحول لرفض: ده كان بيكتب
    // declined/declined على مكالمة المستخدم دوس فيها «قبول» وهو مش عارف.
    // القبول بيتسجل الأول، وبعدها لو المايك فشل بنكمّل سماع بس.
    await CallService.instance.acceptIncoming();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_state.phase == CallPhase.ended) {
          _close();
          return;
        }
        // الرجوع مش إلغاء والمكالمة لسه بترن: ضغطة رجوع بالغلط (أو إيماءة
        // الرجوع في أندرويد) كانت بتلغي المكالمة قبل ما الـoffer يطلع.
        if (_state.phase == CallPhase.outgoing) return;
        unawaited(CallService.instance.hangUp());
      },
      child: CallView(
        state: _state,
        audioReady: CallService.instance.hasAudioTrack,
        onAccept: () => unawaited(_accept()),
        onDecline: () => unawaited(CallService.instance.declineIncoming()),
        onHangUp: () => unawaited(CallService.instance.hangUp()),
        onMute: CallService.instance.toggleMute,
        onSpeaker: () => unawaited(CallService.instance.toggleSpeaker()),
        onFallback: () {
          // الاتصال فشل من غير relay: نرجع للمحادثة عشان يبعت رسالة صوتية.
          CallService.instance.acknowledgeEnded();
          Navigator.of(context).maybePop();
        },
        onRetry: () {
          // الرنين فاضل شغال ومايك المتصل هو اللي فشل: بنعيد المايك على
          // نفس المكالمة بدل ما نبدأ واحدة جديدة.
          // «جرّب المايك تاني» ظاهر كمان لما المكالمة ماشية «سماع بس»
          // (micError)، مش لما mediaFailed بس. قبل كده الضغطة في الحالة دي
          // كانت بتحاول تبدأ مكالمة جديدة على مكالمة قايمة = مفيش أثر.
          if (CallService.instance.mediaFailed ||
              _state.micError.isNotEmpty) {
            unawaited(_retryMediaWithPermission());
            return;
          }
          final chatId = _state.chatId;
          final peerId = _state.peerId;
          if (chatId == null || peerId == null) return;
          final peerName = _state.peerName;
          CallService.instance.acknowledgeEnded();
          unawaited(CallService.instance.startCall(
            chatId: chatId,
            calleeId: peerId,
            peerName: peerName,
          ));
        },
        onContinueWithoutMic: () {
          unawaited(CallService.instance.continueWithoutMic());
        },
        onOpenSettings: () => unawaited(_openSettings()),
        onClose: _close,
      ),
    );
  }
}

/// الواجهة بس: بتعرض الحالة اللي بتاخدها، ومش بتعرف حاجة عن WebRTC.
class CallView extends StatelessWidget {
  const CallView({
    super.key,
    required this.state,
    required this.onAccept,
    required this.onDecline,
    required this.onHangUp,
    required this.onMute,
    required this.onSpeaker,
    this.onFallback,
    this.onRetry,
    this.onContinueWithoutMic,
    this.onOpenSettings,
    this.onClose,
    this.audioReady = true,
  });

  final CallUiState state;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onHangUp;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;

  /// لما الاتصال يفشل: زرار "ابعت رسالة صوتية بدلًا من كده".
  final VoidCallback? onFallback;

  /// إعادة المحاولة بعد فشل الاتصال.
  final VoidCallback? onRetry;

  /// «استمر بدون مايك»: نسمع الطرف التاني بس.
  final VoidCallback? onContinueWithoutMic;

  /// فتح إعدادات النظام (إذن الميكروفون مثلاً).
  final VoidCallback? onOpenSettings;

  /// إغلاق شاشة المكالمة والرجوع.
  final VoidCallback? onClose;

  /// الكتم معطّل لحد ما يبقى فيه تراك صوت جاهز — بدل ما يدوس ويسكت.
  final bool audioReady;

  /// الباد اللي جوّه المكالمة: بيفتح لوحة أرقام DTMF فوق الشاشة.
  void _openDialpad(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.colors.callCanvas,
      builder: (BuildContext context) => InCallDialpad(
        onDigit: (String digit) => CallService.instance.sendDtmf(digit),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final typo = context.typography;
    final name = state.peerName.isNotEmpty ? state.peerName : 'مكالمة صوتية';
    final isActive = state.phase == CallPhase.active;
    final ended = state.phase == CallPhase.ended || state.phase == CallPhase.idle;
    final ringing = state.phase == CallPhase.outgoing ||
        state.phase == CallPhase.connecting ||
        state.phase == CallPhase.incoming;
    final canToggleSpeaker = CallService.instance.supportsSpeakerToggle;

    return Scaffold(
      // خلفية مسطحة من الباليت (emerald = #071210): مفيش تدرّج ولا وهج.
      backgroundColor: c.callCanvas,
      body: SafeArea(
        child: ValueListenableBuilder<bool>(
          valueListenable: NetworkStatus.instance.online,
          builder: (context, online, _) {
            final offline = !online && !ended;
            final statusLine = callStatusText(
              phase: state.phase,
              note: state.note,
              offline: offline,
            );
            final showQuality =
                offline || (isActive && state.quality != CallQuality.unknown);
            final quality = offline ? CallQuality.poor : state.quality;

            return Center(
              child: ConstrainedBox(
                // على الويب عمود متمركز بأقصى عرض maxWidthForm.
                constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: CallTokens.callButtonsPadH),
                  child: Column(
                    children: <Widget>[
                      const SizedBox(height: CallTokens.callPillTopGap),
                      if (showQuality)
                        _QualityPill(quality: quality, offline: offline)
                      else
                        const SizedBox(height: CallTokens.callPillHeight),
                      const SizedBox(height: CallTokens.callInfoTopGap),
                      Text(
                        name,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: typo.displayTitle
                            .copyWith(color: CallTokens.callGold),
                      ),
                      const SizedBox(height: CallTokens.callStatusGap),
                      // نص الحالة بيدخل بـfade وحركة صغيرة لما المرحلة تتغير (صف ٣٣).
                      TweenAnimationBuilder<double>(
                        key: ValueKey<CallPhase>(state.phase),
                        tween: Tween<double>(begin: 0, end: 1),
                        duration: context.motion.normal,
                        curve: context.motion.standardCurve,
                        builder: (context, t, child) => Opacity(
                          opacity: t,
                          child: Transform.translate(
                            offset: Offset(0, Space.u4 * (1 - t)),
                            child: child,
                          ),
                        ),
                        // liveRegion: سطر الحالة بيتغيّر لوحده («بيرن…» ←
                        // «متصل» ← «انقطع الاتصال»). من غيره قارئ الشاشة
                        // بيفضل ساكت، والمكفوف ما يعرفش إن المكالمة اتصلت.
                        child: Semantics(
                          liveRegion: true,
                          child: Text(
                            statusLine,
                            textAlign: TextAlign.center,
                            style: typo.subtitle
                                .copyWith(color: CallTokens.callStatusText),
                          ),
                        ),
                      ),
                      // APK: `header_text` تحته 16dp وبعده `divider` 0.5dp
                      // (`0x7f0e033a` → `0x7f0e0341`).
                      const SizedBox(height: CallTokens.callHeaderPadV),
                      Container(
                        height: CallTokens.callHeaderDivider,
                        color: CallTokens.callHeaderDividerColor,
                      ),
                      if (isActive || (ended && state.duration > Duration.zero)) ...<Widget>[
                        const SizedBox(height: CallTokens.callTimerGap),
                        Text(
                          formatCallDuration(state.duration),
                          // التايمر دايمًا ltr وأرقام ثابتة العرض عشان ما يهزش.
                          textDirection: TextDirection.ltr,
                          style: typo.pageTitle.copyWith(
                            fontWeight: FontWeight.w600,
                            color: CallTokens.callTextPrimary,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                      Expanded(
                        child: Center(
                          child: _Avatar(
                            state: state,
                            name: name,
                            ringing: ringing,
                          ),
                        ),
                      ),
                      if (!ended && state.micError.isNotEmpty)
                        CallWarningBar(
                          message: state.micError,
                          actionLabel:
                              onOpenSettings != null ? 'افتح الإعدادات' : null,
                          onAction: onOpenSettings,
                        ),
                      if (!ended && state.turnUnavailable)
                        CallWarningBar(
                          message: 'المكالمة ممكن تفشل على شبكات مقفولة',
                        ),
                      // الخيارين مش مربوطين بنجاح الاتصال: بيظهروا في أي مرحلة
                      // فيها مكالمة لسه مفتوحة (بيرن/بيتوصل/جارية).
                      if (!ended && state.micError.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.u12),
                        Wrap(
                          alignment: WrapAlignment.center,
                          spacing: Space.u10,
                          runSpacing: Space.u8,
                          children: <Widget>[
                            if (onRetry != null)
                              AppFilledButton.icon(
                                onPressed: onRetry,
                                icon: const Icon(Icons.refresh_rounded),
                                label: const Text('جرّب المايك تاني'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: c.primary,
                                  foregroundColor: c.onPrimary,
                                ),
                              ),
                            if (onContinueWithoutMic != null)
                              OutlinedButton.icon(
                                onPressed: onContinueWithoutMic,
                                icon: const Icon(Icons.headset_off_rounded),
                                label: const Text('استمر بدون مايك'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: c.onMedia,
                                  side: BorderSide(color: c.onMediaBorder),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: Space.u16),
                      ],
                      if (ended)
                        _EndedActions(
                          state: state,
                          onRetry: onRetry,
                          onFallback: onFallback,
                          onOpenSettings: onOpenSettings,
                          onClose: onClose,
                          onHangUp: onHangUp,
                        )
                      else
                        // APK: هوامش الزرار فوق/تحت 8dp (`0x7f0701d3`).
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            top: CallTokens.callRowMarginTop,
                          ),
                          child: _Buttons(
                            state: state,
                            showSpeaker: canToggleSpeaker,
                            // الكتم بيفضل قابل للضغط: لو مفيش تراك صوت
                            // الخدمة بتقول السبب بدل ما الضغطة تضيع.
                            canMute: true,
                            onDialpad: () => _openDialpad(context),
                            onAccept: onAccept,
                            onDecline: onDecline,
                            onHangUp: onHangUp,
                            onMute: onMute,
                            onSpeaker: onSpeaker,
                          ),
                        ),
                      const SizedBox(height: CallTokens.callFooterGap),
                      Text(
                        'المكالمة مشفرة ومؤمنة بالكامل • Kokly',
                        textAlign: TextAlign.center,
                        style: typo.caption
                            .copyWith(color: CallTokens.callTextDisabled),
                      ),
                      const SizedBox(height: CallTokens.callButtonsBottomGap),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

}

/// نص الحالة الافتراضي لكل مرحلة (لما الخدمة مابتقولش نص أدق).
///
/// «جاري الاتصال…» لحد ما جهاز المستلم يبعت ACK إنه بدأ يرن، وبعدها
/// الخدمة بتحط «بيرن…» في `note`. «متصل» مش «جارية»: المستخدم بيسأل
/// «وصلت ولا لأ؟»، والكلمة اللي بتجاوب هي دي.
String defaultCallNote(CallPhase phase) {
  switch (phase) {
    case CallPhase.outgoing:
      return 'جاري الاتصال…';
    case CallPhase.incoming:
      return 'مكالمة صوتية واردة';
    case CallPhase.connecting:
      return 'بيتوصل…';
    case CallPhase.active:
      return 'متصل';
    case CallPhase.ended:
      return 'انتهت المكالمة';
    case CallPhase.idle:
      return '';
  }
}

/// سطر الحالة تحت اسم المتصل.
///
/// الأولوية: الشبكة مقطوعة ← نص الخدمة (مرفوضة/مشغول/مفيش رد/انقطع
/// الاتصال) ← نص المرحلة. كده مفيش نص قديم بيفضل عالق: أول ما الخدمة
/// تحط نص النهاية، هو اللي بيظهر بدل «بيرن…».
String callStatusText({
  required CallPhase phase,
  required String note,
  bool offline = false,
}) {
  if (offline) return 'بيحاول يعيد الاتصال';
  if (note.isNotEmpty) return note;
  return defaultCallNote(phase);
}

/// مدة المكالمة بصيغة mm:ss (وبتزيد ساعات لو المكالمة طالت).
String formatCallDuration(Duration duration) {
  // نفس المنسّق المركزي: «٠١:٠٥» أو «١:٠٢:٠٣» بأرقام عربية-هندية. قبل كده
  // كانت الشاشة بتكوّن الأرقام بنفسها، فأي تعديل في شكل المدة كان لازم
  // يتعمل في مكانين.
  return Ar.duration(duration);
}

/// أفاتار المتصل محاط بحلقتين رفيعتين، بيتوسّعوا أثناء الرنين بس.
class _Avatar extends StatefulWidget {
  const _Avatar({
    required this.state,
    required this.name,
    required this.ringing,
  });

  final CallUiState state;
  final String name;

  /// «بيرن / بيتوصل / واردة»: الحلقات بتتمدّد. «جارية»: بتثبت.
  final bool ringing;

  @override
  State<_Avatar> createState() => _AvatarState();
}

class _AvatarState extends State<_Avatar> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  bool _shouldRun = false;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: AppMotion.base.callPulse);
    _pulse.addStatusListener(_onPulseStatus);
  }

  // حلقة واحدة تخلص وتبدأ تاني — مفيش `.repeat(` (ممنوع في التطبيق)،
  // وبتتقفل خالص مع مفتاح تقليل الحركة. مسمّى عشان يتشال في dispose.
  void _onPulseStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && _shouldRun) {
      _pulse.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = context.motion;
    _pulse.duration = motion.callPulse;
    _shouldRun = widget.ringing && !motion.locked;
    if (_shouldRun && !_pulse.isAnimating) {
      _pulse.forward(from: 0);
    } else if (!_shouldRun && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void didUpdateWidget(covariant _Avatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ringing != widget.ringing) didChangeDependencies();
  }

  @override
  void dispose() {
    _pulse.removeStatusListener(_onPulseStatus);
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final outer = CallTokens.callRingOuter;
    final inner = CallTokens.callRingInner;
    return AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) {
        final t = _pulse.value;
        return SizedBox(
          width: outer,
          height: outer,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              // الحلقات للعين بس: ممنوع تبلع أي ضغطة. الحلقة الخارجية بتكبر
              // لـ1.12 وقت الرنين وبتعدي على أزرار المكالمة تحت، فلما كانت
              // بتستقبل اللمس كانت أول ضغطة على «إلغاء» تضيع فيها.
              IgnorePointer(
                child: Stack(
                  alignment: Alignment.center,
                  children: <Widget>[
                    // حلقة النبض بتكبر وتخفت أثناء الرنين بس، وبتتقفل فور
                    // «جارية» أو «انتهت».
                    if (widget.ringing)
                      Transform.scale(
                        scale: 1 + t * 0.12,
                        child: _Ring(
                          size: outer,
                          // شفافية متحركة (1−t) من الحركة نفسها، مش قيمة تصميم.
                          color: CallTokens.callGoldBorder
                              .withValues(alpha: 1 - t), // design-lint: ok (شفافية متحركة من قيمة الحركة)
                        ),
                      ),
                    _Ring(size: outer, color: CallTokens.callGoldBorder),
                    _Ring(size: inner, color: CallTokens.callGoldBorder),
                  ],
                ),
              ),
              child!,
            ],
          ),
        );
      },
      child: DecoratedBox(
        // وهج ذهبي حوالين الأفاتار بس (توكن AppShadows.goldGlow).
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: context.shadows.goldGlow,
        ),
        child: Builder(
          builder: (inner) {
            // الأفاتار الافتراضي (لما مفيش صورة) في شاشة المكالمة:
            // دايرة #10201D وأيقونة شخص #25D3B0 — مش رمادي الباليت.
            // بنستبدل ألوان الباليت للفرع ده بس، فـ`UserAvatar` بيفضل هو
            // مصدر الصورة الوحيد ومفيش نسخة تانية من منطق التحميل.
            final colors = inner.colors;
            final theme = Theme.of(inner);
            final extensions = theme.extensions.values
                .where((extension) => extension is! AppColors)
                .toList();
            extensions.add(
              colors.copyWith(
                border: CallTokens.callButtonFill,
                textSecondary: CallTokens.callPersonIcon,
              ),
            );
            return Theme(
              data: theme.copyWith(extensions: extensions),
              child: UserAvatar(
                uid: widget.state.peerId,
                name: widget.name,
                path: widget.state.peerAvatar,
                radius: Sizes.callAvatarSize / 2,
                borderColor: CallTokens.callGoldBorder,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// حلقة رفيعة حوالين أفاتار المكالمة.
class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: color),
      ),
    );
  }
}

/// شريط تنبيه (إذن المايك / شبكة مقفولة) فوق أزرار المكالمة.
/// شريط تحذير في شاشة المكالمة: أيقونة + نص + إجراء اختياري.
///
/// كان `Row` واحد: النص `Expanded` والإجراء `TextButton` بعرضه الطبيعي.
/// على ٣٦٠dp في RTL النص بيلفّ سطرين والإجراء أوسع من الباقي، فالزرار
/// بيتقصّ عند حرف الشاشة («افتح الإعدادات» ظهر «افتح الإعدادا») والشريط
/// بيرتفع لآخر الشاشة فبيبان بره الكارت اللي فوقه.
///
/// فالإجراء بقى على سطر لوحده محاذي للبداية، والنص بيلفّ في سطره.
class CallWarningBar extends StatelessWidget {
  const CallWarningBar({
    super.key,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.u4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.mic_none_rounded, size: Sizes.iconMd, color: c.warning),
              const SizedBox(width: Space.u8),
              Expanded(
                child: Text(
                  message,
                  style: context.typography.meta.copyWith(color: c.warning),
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: onAction,
                child: Text(
                  actionLabel!,
                  style: context.typography.button.copyWith(color: c.warning),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// أزرار شاشة النهاية: إعادة محاولة / رسالة صوتية / إعدادات / إغلاق.
class _EndedActions extends StatelessWidget {
  const _EndedActions({
    required this.state,
    this.onRetry,
    this.onFallback,
    this.onOpenSettings,
    this.onClose,
    required this.onHangUp,
  });

  final CallUiState state;
  final VoidCallback? onRetry;
  final VoidCallback? onFallback;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onClose;
  final VoidCallback onHangUp;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: Space.u10,
      runSpacing: Space.u8,
      children: <Widget>[
        if (state.offersAction && onRetry != null)
          AppFilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('جرّب تاني'),
            style: FilledButton.styleFrom(
              backgroundColor: c.primary,
              foregroundColor: c.onPrimary,
            ),
          ),
        if (state.canFallback && onOpenSettings != null)
          TextButton(
            onPressed: onOpenSettings,
            child: Text(
              'افتح الإعدادات',
              style: context.typography.button.copyWith(color: c.onMedia),
            ),
          ),
        if (state.canFallback)
          OutlinedButton.icon(
            onPressed: onFallback ?? onHangUp,
            icon: const Icon(Icons.mic_none_rounded),
            label: const Text('ابعت رسالة صوتية بدلًا من كده'),
            style: OutlinedButton.styleFrom(
              foregroundColor: c.onMedia,
              side: BorderSide(color: c.onMediaBorder),
            ),
          ),
        if (onClose != null)
          TextButton(
            onPressed: onClose,
            child: Text(
              'إغلاق',
              style: context.typography.button.copyWith(color: c.onMediaDim),
            ),
          ),
      ],
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.state,
    required this.showSpeaker,
    this.canMute = true,
    this.onDialpad,
    required this.onAccept,
    required this.onDecline,
    required this.onHangUp,
    required this.onMute,
    required this.onSpeaker,
  });

  final CallUiState state;

  /// على الويب مفيش تحكم موثوق في السماعة، فالزرار بيتشال.
  final bool showSpeaker;
  final bool canMute;
  final VoidCallback? onDialpad;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onHangUp;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    switch (state.phase) {
      case CallPhase.incoming:
        // RTL: «قبول» عند start (اليمين) و«رفض» عند end.
        // APK (`0x7f0e01b6`): حاويتين بعرض النص (0dp + weight 1) وارتفاع
        // 180dp، والزرار `gravity=bottom` جوّه كل واحدة — مش صف في النص.
        return SizedBox(
          height: CallTokens.callIncomingRowHeight,
          child: Row(
            children: <Widget>[
              Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _CircleButton(
                    icon: Icons.call_rounded,
                    label: 'قبول',
                    color: c.success,
                    foreground: c.onSuccess,
                    solid: true,
                    onTap: onAccept,
                  ),
                ),
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.bottomCenter,
                  child: _CircleButton(
                    icon: Icons.call_end_rounded,
                    label: 'رفض',
                    color: CallTokens.callEndFill,
                    foreground: CallTokens.callOnEnd,
                    solid: true,
                    onTap: onDecline,
                  ),
                ),
              ),
            ],
          ),
        );
      case CallPhase.outgoing:
      case CallPhase.connecting:
        return Row(
          children: <Widget>[
            Expanded(
              child: _CircleButton(
                icon: state.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: state.muted ? 'إلغاء الكتم' : 'كتم',
                active: state.muted,
                enabled: canMute,
                onTap: onMute,
              ),
            ),
            // السماعة متاحة من أول لحظة المكالمة، مش بعد ما تتوصل بس:
            // المستخدم بيحتاج يختار المسار وهو بيرن كمان.
            if (showSpeaker)
              Expanded(
                child: _CircleButton(
                  icon: Icons.volume_up_rounded,
                  label: 'مكبر الصوت',
                  active: state.speakerOn,
                  onTap: onSpeaker,
                ),
              ),
            Expanded(
              child: _CircleButton(
                icon: Icons.call_end_rounded,
                label: 'إلغاء',
                color: CallTokens.callEndFill,
                foreground: CallTokens.callOnEnd,
                solid: true,
                onTap: onHangUp,
              ),
            ),
          ],
        );
      case CallPhase.active:
        return Row(
          children: <Widget>[
            Expanded(
              child: _CircleButton(
                icon: state.muted ? Icons.mic_off_rounded : Icons.mic_rounded,
                label: state.muted ? 'إلغاء الكتم' : 'كتم',
                active: state.muted,
                enabled: canMute,
                onTap: onMute,
              ),
            ),
            if (showSpeaker)
              Expanded(
                child: _CircleButton(
                  icon: Icons.volume_up_rounded,
                  label: 'مكبر الصوت',
                  active: state.speakerOn,
                  onTap: onSpeaker,
                ),
              ),
            if (onDialpad != null)
              Expanded(
                child: _CircleButton(
                  icon: Icons.dialpad_rounded,
                  label: 'لوحة الأرقام',
                  onTap: onDialpad!,
                ),
              ),
            Expanded(
              child: _CircleButton(
                icon: Icons.call_end_rounded,
                label: 'إنهاء',
                color: CallTokens.callEndFill,
                foreground: CallTokens.callOnEnd,
                solid: true,
                onTap: onHangUp,
              ),
            ),
          ],
        );
      case CallPhase.ended:
      case CallPhase.idle:
        return const SizedBox.shrink();
    }
  }
}

/// دايرة زرار المكالمة.
///
/// غير مفعّل: دايرة بحد [AppColors.onMediaBorder] وأيقونة onMedia.
/// مفعّل (كتم/مكبر): بتقلب لـonMedia وأيقونة mediaCanvas عشان الحالة تبان
/// بلمحة. أزرار الرد/الرفض/الإنهاء [solid] بلون danger/success وظل floating.
class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color,
    this.foreground,
    this.active = false,
    this.solid = false,
    this.enabled = true,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  /// لون دايرة [solid] (danger/success).
  final Color? color;

  /// لون الأيقونة فوق [color].
  final Color? foreground;
  final bool active;
  final bool solid;

  /// معطّل: الزرار بيبان باهت ومش بياخد لمس.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color fg;
    final Color border;
    if (active) {
      // مفعّل (كتم/مكبر): دايرة ذهبية كاملة وأيقونة غامقة.
      fill = CallTokens.callGold;
      fg = CallTokens.callOnGold;
      border = CallTokens.callGold;
    } else if (solid) {
      // قبول/رفض/إنهاء: دايرة ملونة بحد نفس اللون.
      fill = color ?? CallTokens.callEndFill;
      fg = foreground ?? CallTokens.callOnEnd;
      border = fill;
    } else {
      // عادي: دايرة غامقة بحد ذهبي رفيع وأيقونة ذهبية.
      fill = CallTokens.callButtonFill;
      fg = CallTokens.callGold;
      border = CallTokens.callGoldBorder;
    }

    final Color fillOut = enabled ? fill : fill.withValues(alpha: CallTokens.disabledButtonAlpha);
    final Color fgOut = enabled ? fg : fg.withValues(alpha: CallTokens.disabledButtonAlpha);

    // الاسم تحت الدايرة جزء من الزرار: قبل كده كان للنظر بس، والدوس عليه
    // مكانش بيعمل حاجة — مساحة ميتة تحت كل زرار مكالمة. الدايرة جواها
    // InkWell بيعمل الـripple، والـGestureDetector ده بيمسك الاسم.
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? onTap : null,
      child: Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        // ضغطة أزرار المكالمة أعمق من الأزرار العادية: 0.92 (صف ٣٥).
        Pressable(
          scale: 0.92,
            // كل أزرار المكالمة (قبول/رفض/كتم/سماعة/إنهاء) بتمر من هنا:
            // نبضة واحدة أول ما الصباع تنزل، بدل ما الزرار يبقى ساكت.
            haptic: PressHaptic.impact,
          borderRadius: BorderRadius.circular(Sizes.callButtonSize / 2),
          child: Semantics(
          button: true,
          label: label,
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: solid
                  ? context.shadows.floating
                  : (active ? context.shadows.goldGlow : null),
            ),
            child: Material(
              color: fillOut,
              shape: CircleBorder(
                side: BorderSide(
                  color: border,
                  width: Sizes.borderWidth,
                ),
              ),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: enabled ? onTap : null,
                child: SizedBox(
                  // مقاس زرار المكالمة من التوكنز (٦٤) مش رقم فراغ.
                  width: Sizes.callButtonSize,
                  height: Sizes.callButtonSize,
                  child: Icon(icon, color: fgOut, size: CallTokens.callIconSize),
                ),
              ),
            ),
          ),
        ),
        ),
        // الاسم تحت الدايرة زي واتساب: الدايرة لوحدها مش بتقول الزرار
        // بيعمل إيه (سهم مقطوع = رفض؟ إلغاء؟). النص مخفي عن قارئ الشاشة
        // لأن الاسم متحطوط في Semantics فوق أصلًا.
        ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsetsDirectional.only(top: Space.u8),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: context.texts.bodySmall?.copyWith(
                color: CallTokens.callStatusText,
                height: 1.2,
              ),
            ),
          ),
        ),
      ],
      ),
    );
  }
}

/// مؤشر جودة المكالمة: نقطة لونها بيقول الحال، والنص جنبها.
class _QualityPill extends StatelessWidget {
  const _QualityPill({required this.quality, this.offline = false});

  final CallQuality quality;

  /// الشبكة قطعت: الشارة بتبقى «انقطع الاتصال» بلون الخطر.
  final bool offline;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final (color, label) = offline
        ? (c.danger, 'انقطع الاتصال')
        : switch (quality) {
            CallQuality.good => (c.success, 'جودة الاتصال: ممتازة'),
            CallQuality.fair => (c.warning, 'جودة الاتصال: متوسطة'),
            CallQuality.poor => (c.danger, 'جودة الاتصال: ضعيفة'),
            CallQuality.unknown => (c.textSecondary, ''),
          };
    return Container(
      // ارتفاع أدنى مش ثابت: مع تكبير الخط النص بيكبر والشارة كانت بتقصه.
      constraints: const BoxConstraints(minHeight: CallTokens.callPillHeight),
      padding: const EdgeInsets.symmetric(
        horizontal: CallTokens.callPillPadH,
        vertical: CallTokens.callPillPadV,
      ),
      decoration: BoxDecoration(
        color: c.card,
        border: Border.all(color: c.border, width: Sizes.borderWidth),
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: CallTokens.callPillDot,
            height: CallTokens.callPillDot,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: Space.u6),
          Text(
            label,
            style: context.typography.meta.copyWith(color: c.textPrimary),
          ),
        ],
      ),
    );
  }
}
