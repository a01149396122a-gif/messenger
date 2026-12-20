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
      unawaited(_ensureMic());
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _closeTimer?.cancel();
    super.dispose();
  }

  Future<void> _ensureMic() async {
    if (!mounted) return;
    try {
      await askForPermission(context, AppPermission.microphone);
    } catch (_) {
      // لو الإذن مرفوض المكالمة هتفشل بنفسها وهنقول السبب
    }
  }

  void _onState(CallUiState state) {
    if (!mounted) return;
    setState(() => _state = state);
    if (state.phase == CallPhase.ended) {
      _closeTimer?.cancel();
      _closeTimer = Timer(const Duration(milliseconds: 1700), () { // design-lint: ok
        CallService.instance.acknowledgeEnded();
        if (mounted) Navigator.of(context).maybePop();
      });
    }
  }

  Future<void> _accept() async {
    await _ensureMic();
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
          CallService.instance.acknowledgeEnded();
          Navigator.of(context).maybePop();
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
  });

  final CallUiState state;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback onHangUp;
  final VoidCallback onMute;
  final VoidCallback onSpeaker;

  /// لما الاتصال يفشل: زرار "ابعت رسالة صوتية بدلًا من كده".
  final VoidCallback? onFallback;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = state.peerName.isNotEmpty ? state.peerName : 'مكالمة صوتية';
    final isActive = state.phase == CallPhase.active;
    final note = state.note.isNotEmpty ? state.note : _defaultNote(state.phase);

    // شاشة الانتهاء/الفشل بتتوسّط بالكامل: مفيش أزرار تحت، فمفيش سبب
    // نسيبه فوق والمحتوى كله في نص الشاشة.
    if (state.phase == CallPhase.ended || state.phase == CallPhase.idle) {
      return Scaffold(
        backgroundColor: context.colors.surface,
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
                      color: context.colors.onMedia,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    note,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                  if (state.canFallback) ...<Widget>[
                    const SizedBox(height: 22),
                    OutlinedButton.icon(
                      onPressed: onFallback ?? onHangUp,
                      icon: const Icon(Icons.mic_none, size: 18),
                      label: const Text('ابعت رسالة صوتية بدلًا من كده'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.primary,
                        side: BorderSide(color: context.colors.primary.withValues(alpha: 0.45)),
                      ),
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
      backgroundColor: context.colors.surface,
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
                  color: context.colors.onMedia,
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
                      fontSize: 18, // design-lint: ok
                      fontWeight: FontWeight.w500,
                      color: context.colors.primary,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    )
                  : theme.textTheme.bodyLarge?.copyWith(
                      color: context.colors.textSecondary,
                    ),
            ),
            const Spacer(flex: 3),
            _Buttons(
              state: state,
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

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '؟' : trimmed.characters.first;
    return Container(
      width: 108,
      height: 108,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.colors.card,
        border: Border.all(color: context.colors.primary.withValues(alpha: 0.45), width: 2),
      ),
      alignment: Alignment.center,
      child: Text(
        letter,
        style: Theme.of(context).textTheme.displaySmall?.copyWith(
              color: context.colors.onMedia,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons({
    required this.state,
    required this.onAccept,
    required this.onDecline,
    required this.onHangUp,
    required this.onMute,
    required this.onSpeaker,
  });

  final CallUiState state;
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
              color: context.colors.danger,
              onTap: onDecline,
            ),
            _CircleButton(
              icon: Icons.call,
              label: 'قبول',
              color: context.colors.primary,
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
              color: context.colors.card,
              active: state.muted,
              onTap: onMute,
            ),
            _CircleButton(
              icon: Icons.call_end,
              label: 'إلغاء',
              color: context.colors.danger,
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
              color: context.colors.card,
              active: state.muted,
              onTap: onMute,
            ),
            _CircleButton(
              icon: state.speakerOn ? Icons.volume_up : Icons.volume_down,
              label: 'مكبر الصوت',
              color: context.colors.card,
              active: state.speakerOn,
              onTap: onSpeaker,
            ),
            _CircleButton(
              icon: Icons.call_end,
              label: 'إنهاء',
              color: context.colors.danger,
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
          color: active ? context.colors.primary : color,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 72,
              height: 72,
              child: Icon(
                icon,
                color: active ? context.colors.mediaScrim : context.colors.onMedia,
                size: 30,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: context.colors.textSecondary,
              ),
        ),
      ],
    );
  }
}
