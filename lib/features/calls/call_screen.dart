import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';
import '../permissions/permission_prompt.dart';
import 'call_service.dart';

/// شاشة المكالمة: صادرة / واردة / جارية / انتهت.
///
/// [CallScreen] بتربط الشاشة بالخدمة، و[CallView] هي الواجهة نفسها (بتاخد
/// الحالة والزرار كمعاملات) عشان تتختبر وتتصوّر من غير جهاز.
///
/// ملاحظة خط مهمة: مفيش أي `fontFamily` مكتوب هنا. الخط بييجي من ثيم
/// التطبيق، فلو الثيم اتغيّر لخط النظام الشاشة بتتغير معاه من غير أي تعديل.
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
    // ممكن الشاشة تتفتح على مكالمة اتقبلت من إشعار النظام: نتأكد من إذن
    // المايك برضه قبل ما الصوت يبدأ.
    if (_state.phase == CallPhase.connecting) {
      unawaited(_verifyMicForOngoing());
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _closeTimer?.cancel();
    super.dispose();
  }

  /// بتتأكد من إذن الميكروفون وبترجّع هل نقدر نكمل ولا لأ.
  ///
  /// قبل كده كانت بتبلع النتيجة، فالمستخدم يرفض الميكروفون والمكالمة تتقبل
  /// والطرف التاني يسمع سكوت. دلوقتي مفيش قبول من غير إذن.
  /// مكالمة اتقبلت من إشعار النظام: لو الميكروفون مرفوض بنقفل بدل سكوت.
  Future<void> _verifyMicForOngoing() async {
    final allowed = await _ensureMic();
    if (!allowed) await CallService.instance.hangUp();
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
    if (state.phase != CallPhase.ended) {
      // مكالمة جديدة (إعادة محاولة) أو رجوع لمرحلة شغالة: مفيش قفل تلقائي.
      _closeTimer?.cancel();
      _closeTimer = null;
      return;
    }
    _closeTimer?.cancel();
    // شاشة الفشل فيها قرار للمستخدم (جرّب تاني/إعدادات/رسالة صوتية)، فما
    // ينفعش نقفلها لوحدنا. شاشة الانتهاء العادية بتقفل لوحدها بعد ثانيتين.
    if (state.canFallback) return;
    _closeTimer = Timer(const Duration(seconds: 2), _close);
  }

  /// بتقفل شاشة المكالمة وترجّع المستخدم لمكانه.
  void _close() {
    _closeTimer?.cancel();
    _closeTimer = null;
    // acknowledgeEnded بترجّع الخدمة لـidle، والـCallScreenHost بيشيل
    // الشاشة من الـnavigator لما يوصل idle.
    CallService.instance.acknowledgeEnded();
  }

  Future<void> _accept() async {
    final allowed = await _ensureMic();
    if (!allowed) {
      // من غير ميكروفون مفيش مكالمة: بنرفض بدل ما الطرف التاني يسمع سكوت.
      await CallService.instance.declineIncoming();
      return;
    }
    if (!mounted) return;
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
        unawaited(CallService.instance.hangUp());
      },
      child: CallView(
        state: _state,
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
    this.onOpenSettings,
    this.onClose,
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

  /// فتح إعدادات النظام (إذن الميكروفون مثلاً).
  final VoidCallback? onOpenSettings;

  /// إغلاق شاشة المكالمة والرجوع.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = state.peerName.isNotEmpty ? state.peerName : 'مكالمة صوتية';
    final isActive = state.phase == CallPhase.active;
    final note = state.note.isNotEmpty ? state.note : _defaultNote(state.phase);
    final canToggleSpeaker = CallService.instance.supportsSpeakerToggle;

    // شاشة الانتهاء/الفشل بتتوسّط بالكامل: مفيش أزرار تحت، فمفيش سبب
    // نسيبه فوق والمحتوى كله في نص الشاشة.
    if (state.phase == CallPhase.ended || state.phase == CallPhase.idle) {
      return Scaffold(
        backgroundColor: Tokens.canvas,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Avatar(name: name),
                  const SizedBox(height: 22),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    note,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: Tokens.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 22),
                  if (state.canFallback && onRetry != null)
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('جرّب تاني'),
                      style: FilledButton.styleFrom(
                        backgroundColor: Tokens.accentCyan,
                        foregroundColor: Colors.black,
                      ),
                    ),
                  if (state.canFallback && onOpenSettings != null) ...<Widget>[
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: onOpenSettings,
                      child: const Text('افتح الإعدادات'),
                    ),
                  ],
                  if (state.canFallback) ...<Widget>[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: onFallback ?? onHangUp,
                      icon: const Icon(Icons.mic_none, size: 18),
                      label: const Text('ابعت رسالة صوتية بدلًا من كده'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Tokens.accentCyan,
                        side: const BorderSide(color: Tokens.accentCyanBorder),
                      ),
                    ),
                  ],
                  // مفيش شاشة عالقة: زرار إغلاق ظاهر دايمًا، والشاشة بترجع
                  // لوحدها كمان لو مفيش قرار من المستخدم.
                  if (onClose != null) ...<Widget>[
                    const SizedBox(height: 14),
                    TextButton(
                      onPressed: onClose,
                      child: const Text('إغلاق'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: Tokens.canvas,
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(flex: 2),
            _Avatar(name: name),
            const SizedBox(height: 22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              isActive ? formatCallDuration(state.duration) : note,
              textAlign: TextAlign.center,
              // أرقام بعرض ثابت (tabular figures) من الثيم نفسه، عشان
              // المدة ما تتحركش كل ثانية.
              style: isActive
                  ? theme.textTheme.labelSmall?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w500,
                      color: Tokens.accentCyan,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    )
                  : theme.textTheme.bodyLarge?.copyWith(
                      color: Tokens.textSecondary,
                    ),
            ),
            if (isActive && state.quality != CallQuality.unknown) ...<Widget>[
              const SizedBox(height: 8),
              _QualityBadge(quality: state.quality),
            ],
            if (state.turnUnavailable &&
                (state.phase == CallPhase.outgoing ||
                    state.phase == CallPhase.connecting)) ...<Widget>[
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  'المكالمة ممكن تفشل على شبكات مقفولة',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Tokens.warning,
                      ),
                ),
              ),
            ],
            const Spacer(flex: 3),
            _Buttons(
              state: state,
              showSpeaker: canToggleSpeaker,
              onAccept: onAccept,
              onDecline: onDecline,
              onHangUp: onHangUp,
              onMute: onMute,
              onSpeaker: onSpeaker,
            ),
            const SizedBox(height: 42),
          ],
        ),
      ),
    );
  }

  static String _defaultNote(CallPhase phase) {
    switch (phase) {
      case CallPhase.outgoing:
        return 'بيرن…';
      case CallPhase.incoming:
        return 'مكالمة صوتية واردة';
      case CallPhase.connecting:
        return 'بيتوصل…';
      case CallPhase.active:
        return '';
      case CallPhase.ended:
        return 'انتهت المكالمة';
      case CallPhase.idle:
        return '';
    }
  }
}

/// مدة المكالمة بصيغة mm:ss (وبتزيد ساعات لو المكالمة طالت).
String formatCallDuration(Duration duration) {
  final total = duration.inSeconds;
  final hours = total ~/ 3600;
  final minutes = (total % 3600) ~/ 60;
  final seconds = total % 60;
  final mm = minutes.toString().padLeft(2, '0');
  final ss = seconds.toString().padLeft(2, '0');
  if (hours > 0) return '${hours.toString().padLeft(2, '0')}:$mm:$ss';
  return '$mm:$ss';
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name});

  final String name;

  /// دايرة سطح الثيم وفيها أيقونة شخص، زي أفاتار واتساب الافتراضي: مفيش
  /// حرف ولا دايرة بيضا.
  ///
  /// لما `UserAvatar` المشترك (lib/features/common/user_avatar.dart) ينزل
  /// على الفرع مع الدمج، السطر ده بيتحول لـ
  /// `UserAvatar(name: name, radius: 54, borderColor: Tokens.accentCyanBorder)`
  /// وبس.
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Tokens.surface3,
        border: Border.all(color: Tokens.accentCyanBorder, width: 2),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.person,
        size: 54,
        color: Tokens.textSecondary,
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.state,
    required this.showSpeaker,
    required this.onAccept,
    required this.onDecline,
    required this.onHangUp,
    required this.onMute,
    required this.onSpeaker,
  });

  final CallUiState state;

  /// على الويب مفيش تحكم موثوق في السماعة، فالزرار بيتشال.
  final bool showSpeaker;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onHangUp;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;

  @override
  Widget build(BuildContext context) {
    switch (state.phase) {
      case CallPhase.incoming:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _CircleButton(
              icon: Icons.call_end,
              label: 'رفض',
              color: Tokens.accentCrimson,
              onTap: onDecline,
            ),
            _CircleButton(
              icon: Icons.call,
              label: 'قبول',
              color: Tokens.accentCyan,
              onTap: onAccept,
            ),
          ],
        );
      case CallPhase.outgoing:
      case CallPhase.connecting:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _CircleButton(
              icon: state.muted ? Icons.mic_off : Icons.mic,
              label: state.muted ? 'إلغاء الكتم' : 'كتم',
              color: Tokens.surface3,
              active: state.muted,
              onTap: onMute,
            ),
            _CircleButton(
              icon: Icons.call_end,
              label: 'إلغاء',
              color: Tokens.accentCrimson,
              onTap: onHangUp,
            ),
          ],
        );
      case CallPhase.active:
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _CircleButton(
              icon: state.muted ? Icons.mic_off : Icons.mic,
              label: state.muted ? 'إلغاء الكتم' : 'كتم',
              color: Tokens.surface3,
              active: state.muted,
              onTap: onMute,
            ),
            if (showSpeaker)
              _CircleButton(
                icon: state.speakerOn ? Icons.volume_up : Icons.volume_down,
                label: 'مكبر الصوت',
                color: Tokens.surface3,
                active: state.speakerOn,
                onTap: onSpeaker,
              ),
            _CircleButton(
              icon: Icons.call_end,
              label: 'إنهاء',
              color: Tokens.accentCrimson,
              onTap: onHangUp,
            ),
          ],
        );
      case CallPhase.ended:
      case CallPhase.idle:
        return const SizedBox.shrink();
    }
  }
}

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: active ? Tokens.accentCyan : color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 72,
              height: 72,
              child: Icon(
                icon,
                color: active ? Colors.black : Colors.white,
                size: 30,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: Tokens.textSecondary,
              ),
        ),
      ],
    );
  }
}

/// مؤشر جودة المكالمة: نقطة لونها بيقول الحال، والنص جنبها.
class _QualityBadge extends StatelessWidget {
  const _QualityBadge({required this.quality});

  final CallQuality quality;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (quality) {
      CallQuality.good => (Tokens.success, 'جودة كويسة'),
      CallQuality.fair => (Tokens.warning, 'جودة متوسطة'),
      CallQuality.poor => (Tokens.accentCrimson, 'جودة ضعيفة'),
      CallQuality.unknown => (Tokens.textSecondary, ''),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Tokens.textSecondary,
              ),
        ),
      ],
    );
  }
}
