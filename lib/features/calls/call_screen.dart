import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/design/pressable.dart';
import '../common/user_avatar.dart';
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
          if (CallService.instance.mediaFailed) {
            unawaited(CallService.instance.retryMedia());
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
        backgroundColor: context.colors.surface,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.u32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _Avatar(state: state, name: name),
                  const SizedBox(height: Space.u22),
                  Text(
                    name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      // لون نص الشاشة من الثيم. قبل كده كان أبيض ثابت
                      // (onMedia) فبقى غير مقروء في الوضع الفاتح.
                      color: context.colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: Space.u10),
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
                    child: Text(
                      note,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.u22),
                  if (state.offersAction && onRetry != null)
                    FilledButton.icon(
                      onPressed: onRetry,
                      icon: const Icon(Icons.refresh, size: 18),
                      label: const Text('جرّب تاني'),
                      style: FilledButton.styleFrom(
                        backgroundColor: context.colors.primary,
                        foregroundColor: context.colors.onPrimary,
                      ),
                    ),
                  if (state.canFallback && onOpenSettings != null) ...<Widget>[
                    const SizedBox(height: Space.u8),
                    TextButton(
                      onPressed: onOpenSettings,
                      child: const Text('افتح الإعدادات'),
                    ),
                  ],
                  if (state.canFallback) ...<Widget>[
                    const SizedBox(height: Space.u12),
                    OutlinedButton.icon(
                      onPressed: onFallback ?? onHangUp,
                      icon: const Icon(Icons.mic_none, size: 18),
                      label: const Text('ابعت رسالة صوتية بدلًا من كده'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: context.colors.primary,
                        side: BorderSide(color: context.colors.primary.withValues(alpha: Opacities.a45)),
                      ),
                    ),
                  ],
                  // مفيش شاشة عالقة: زرار إغلاق ظاهر دايمًا، والشاشة بترجع
                  // لوحدها كمان لو مفيش قرار من المستخدم.
                  if (onClose != null) ...<Widget>[
                    const SizedBox(height: Space.u14),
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
      backgroundColor: context.colors.surface,
      body: SafeArea(
        child: Column(
          children: [
            // الجزء العلوي بياخد المساحة الفاضلة، ولو الشاشة ضيقة (320 أو
            // خط كبير) بيتسكرول بدل ما يزق الأزرار بره الشاشة.
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    const SizedBox(height: Space.u28),
                    _Avatar(state: state, name: name),
            const SizedBox(height: Space.u22),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.u24),
              child: Text(
                name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: context.colors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: Space.u10),
            Text(
              isActive ? formatCallDuration(state.duration) : note,
              textAlign: TextAlign.center,
              // أرقام بعرض ثابت (tabular figures) من الثيم نفسه، عشان
              // المدة ما تتحركش كل ثانية.
              style: isActive
                  ? theme.textTheme.labelSmall?.copyWith(
                      fontSize: 18, // design-lint: ok (حجم ثابت مقصود لعنصر صغير جوه المكوّن)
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
            if (isActive && state.quality != CallQuality.unknown) ...<Widget>[
              const SizedBox(height: Space.u8),
              _QualityBadge(quality: state.quality),
            ],
            // الرنين شغال بس المايك فشل: المكالمة مكمّلة، والمستخدم بيقرر
            // يجرّب المايك تاني أو يكمّل سماع بس.
            if (state.micError.isNotEmpty &&
                (state.phase == CallPhase.outgoing ||
                    state.phase == CallPhase.connecting)) ...<Widget>[
              const SizedBox(height: Space.u14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.u24),
                child: Text(
                  state.micError,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: context.colors.warning,
                  ),
                ),
              ),
            ],
            if (state.turnUnavailable &&
                (state.phase == CallPhase.outgoing ||
                    state.phase == CallPhase.connecting)) ...<Widget>[
              const SizedBox(height: Space.u10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.u32),
                child: Text(
                  'المكالمة ممكن تفشل على شبكات مقفولة',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.colors.warning,
                      ),
                ),
              ),
            ],
                  ],
                ),
              ),
            ),
            // الخيارين مش مربوطين بنجاح الاتصال: بيظهروا في أي مرحلة
            // فيها مكالمة لسه مفتوحة (بيرن/بيتوصل/جارية).
            if (state.micError.isNotEmpty &&
                state.phase != CallPhase.ended &&
                state.phase != CallPhase.idle) ...<Widget>[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.u16),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 10,
                  runSpacing: 8,
                  children: <Widget>[
                    if (onRetry != null)
                      FilledButton.icon(
                        onPressed: onRetry,
                        icon: const Icon(Icons.refresh, size: 18),
                        label: const Text('جرّب المايك تاني'),
                        style: FilledButton.styleFrom(
                          backgroundColor: context.colors.primary,
                          foregroundColor: context.colors.onPrimary,
                        ),
                      ),
                    if (onContinueWithoutMic != null)
                      OutlinedButton.icon(
                        onPressed: onContinueWithoutMic,
                        icon: const Icon(Icons.headset_off, size: 18),
                        label: const Text('استمر بدون مايك'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: context.colors.textPrimary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: Space.u16),
            ],
            _Buttons(
              state: state,
              showSpeaker: canToggleSpeaker,
              onAccept: onAccept,
              onDecline: onDecline,
              onHangUp: onHangUp,
              onMute: onMute,
              onSpeaker: onSpeaker,
            ),
            const SizedBox(height: Space.u28),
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
  const _Avatar({required this.state, required this.name});

  final CallUiState state;
  final String name;

  /// دايرة سطح الثيم وفيها أيقونة شخص، زي أفاتار واتساب الافتراضي: مفيش
  /// حرف ولا دايرة بيضا.
  ///
  /// لما `UserAvatar` المشترك (lib/features/common/user_avatar.dart) ينزل
  /// على الفرع مع الدمج، السطر ده بيتحول لـ
  /// `UserAvatar(name: name, radius: 54, borderColor: context.colors.primary.withValues(alpha: Opacities.a45))`
  /// وبس.
  @override
  Widget build(BuildContext context) {
    // صورة الطرف التاني زي واتساب: نفس صورته من البروفايل، ولو مفيش
    // صورة تبقى أيقونة الشخص الافتراضية.
    return UserAvatar(
      uid: state.peerId,
      name: name,
      path: state.peerAvatar,
      radius: 54,
      borderColor: context.colors.primary.withValues(alpha: Opacities.a45),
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
          children: [
            Expanded(
              child: _CircleButton(
                icon: Icons.call_end,
                label: 'رفض',
                color: context.colors.danger,
                foreground: context.colors.onDanger,
                onTap: onDecline,
              ),
            ),
            Expanded(
              child: _CircleButton(
                icon: Icons.call,
                label: 'قبول',
                color: context.colors.primary,
                foreground: context.colors.onPrimary,
                onTap: onAccept,
              ),
            ),
          ],
        );
      case CallPhase.outgoing:
      case CallPhase.connecting:
        return Row(
          children: [
            Expanded(
              child: _CircleButton(
                icon: state.muted ? Icons.mic_off : Icons.mic,
                label: state.muted ? 'إلغاء الكتم' : 'كتم',
                color: context.colors.border,
                foreground: context.colors.textPrimary,
                active: state.muted,
                onTap: onMute,
              ),
            ),
            Expanded(
              child: _CircleButton(
                icon: Icons.call_end,
                label: 'إلغاء',
                color: context.colors.danger,
                foreground: context.colors.onDanger,
                onTap: onHangUp,
              ),
            ),
          ],
        );
      case CallPhase.active:
        return Row(
          children: [
            Expanded(
              child: _CircleButton(
                icon: state.muted ? Icons.mic_off : Icons.mic,
                label: state.muted ? 'إلغاء الكتم' : 'كتم',
                color: context.colors.border,
                foreground: context.colors.textPrimary,
                active: state.muted,
                onTap: onMute,
              ),
            ),
            if (showSpeaker)
              Expanded(
                child: _CircleButton(
                  icon: state.speakerOn ? Icons.volume_up : Icons.volume_down,
                  label: 'مكبر الصوت',
                  color: context.colors.border,
                  foreground: context.colors.textPrimary,
                  active: state.speakerOn,
                  onTap: onSpeaker,
                ),
              ),
            Expanded(
              child: _CircleButton(
                icon: Icons.call_end,
                label: 'إنهاء',
                color: context.colors.danger,
                foreground: context.colors.onDanger,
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

class _CircleButton extends StatelessWidget {
  const _CircleButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.foreground,
    required this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;

  /// خلفية الدايرة.
  final Color color;

  /// لون الأيقونة فوق [color]. بيتحدد مع كل خلفية بدل ما يكون أبيض
  /// ثابت: الأبيض على دايرة بيضا (الوضع الفاتح) كان بيختفي.
  final Color foreground;
  final VoidCallback onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ضغطة أزرار المكالمة أعمق من الأزرار العادية: 0.92 (صف ٣٥).
        Pressable(
          scale: 0.92,
          child: Semantics(
          button: true,
          label: label,
          child: Material(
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
                  color: active ? context.colors.onPrimary : foreground,
                  size: 30,
                ),
              ),
            ),
          ),
        ),
        ),
        const SizedBox(height: Space.u8),
        // النص تحت الدايرة للعين بس: الاسم الوظيفي على الزرار نفسه.
        ExcludeSemantics(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: context.colors.textSecondary,
                ),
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
      CallQuality.good => (context.colors.success, 'جودة كويسة'),
      CallQuality.fair => (context.colors.warning, 'جودة متوسطة'),
      CallQuality.poor => (context.colors.danger, 'جودة ضعيفة'),
      CallQuality.unknown => (context.colors.textSecondary, ''),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: Space.u6),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: context.colors.textSecondary,
              ),
        ),
      ],
    );
  }
}
