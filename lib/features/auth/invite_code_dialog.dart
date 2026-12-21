import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:flutter/services.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';

/// مفتاح «المستخدم داس بعدين» في SharedPreferences، لكل مستخدم لوحده.
const String _kInvitePromptDismissed = 'invite_prompt_dismissed_';

/// هل المستخدم قفل شاشة كود الدعوة قبل كده؟ لو آه، الشاشة الكاملة ما
/// تظهرش تاني بعد reload — الكود يفضل متاح من الإعدادات وقت ما يحبه.
Future<bool> invitePromptDismissed(String userId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('$_kInvitePromptDismissed$userId') ?? false;
  } on Exception {
    // مفيش تخزين؟ منعرضهاش مرتين في نفس الجلسة على الأقل.
    return false;
  }
}

/// بيسجّل إن المستخدم شاف الشاشة وقفلها.
Future<void> markInvitePromptDismissed(String userId) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('$_kInvitePromptDismissed$userId', true);
  } on Exception {
    // أسوأ حالة: الشاشة تظهر تاني. مش مستاهل تعطيل أي حاجة.
  }
}

/// خانة كود الدعوة.
///
/// التطبيق invite-only: الحساب الجديد مش قادر يعمل محادثة قبل ما يستخدم
/// كود. الخانة دي بتفتح من مكانين — بعد التسجيل، ومن الإعدادات — عشان
/// اللي فاته الكود في الأول يلاقيه بسهولة بدل ما يتوه في قايمة فاضية.
///
/// بترجّع `true` لو الكود اتحقق، و`false` لو المستخدم قفل.
Future<bool> showInviteCodeDialog(
  BuildContext context,
  ChatRepository repository, {
  String? subtitle,
}) async {
  final result = await showAppDialog<bool>(
    context: context,
    builder: (context) => InviteCodePrompt(
      repository: repository,
      subtitle: subtitle,
      onDone: (activated) => Navigator.of(context).pop(activated),
    ),
  );
  return result == true;
}

class InviteCodePrompt extends StatefulWidget {
  const InviteCodePrompt({
    super.key,
    required this.repository,
    required this.onDone,
    this.subtitle,
  });

  final ValueChanged<bool> onDone;

  final ChatRepository repository;
  final String? subtitle;

  @override
  State<InviteCodePrompt> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState extends State<InviteCodePrompt> {
  final TextEditingController _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final code = _code.text.trim().toUpperCase();
    if (code.isEmpty) {
      setState(() => _error = 'اكتب الكود الأول');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final activated = await widget.repository.redeemInvite(code);
      if (!mounted) return;
      if (activated) {
        widget.onDone(true);
      } else {
        setState(() => _error = 'الكود ما اتفعّلش. اتأكد منه وجرّب تاني.');
      }
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      // حوار 460 بـr20 وحد ذهبي وظل عائم.
      backgroundColor: context.colors.card,
      // متناظر أفقيًا فمش محتاج نسخة اتجاهية.
      insetPadding: const EdgeInsets.symmetric(
        horizontal: Space.u16,
        vertical: Space.u24,
      ),
      contentPadding: const EdgeInsets.all(Space.u20),
      titlePadding: const EdgeInsetsDirectional.fromSTEB(
        Space.u20,
        Space.u20,
        Space.u20,
        Space.u8,
      ),
      actionsPadding: const EdgeInsetsDirectional.fromSTEB(
        Space.u20,
        0,
        Space.u20,
        Space.u20,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r20),
        side: BorderSide(
          color: context.colors.accentGoldBorder,
          width: Sizes.borderWidth,
        ),
      ),
      title: Text(
        'عندك كود دعوة؟',
        style: context.typography.dialogTitle.copyWith(
          color: context.colors.textPrimary,
        ),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.subtitle ??
                'التطبيق للأصحاب بس دلوقتي. اكتب الكود اللي وصلك وهتقدر تبدأ محادثات.',
            style: context.typography.subtitle.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
          SizedBox(height: context.spacing.md),
          TextField(
            controller: _code,
            enabled: !_busy,
            textDirection: TextDirection.ltr,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
              // ١٦: أكواد الدعوة في الاختبارات والتجارب أطول من ٨
              // (E2EANDROID)، والقص عند ٨ كان بيحوّلها E2EANDRO.
              LengthLimitingTextInputFormatter(16),
            ],
            onSubmitted: (_) => _submit(),
            style: context.typography.chatTitle.copyWith(
              color: context.colors.textPrimary,
            ),
            decoration: settingsFieldDecoration(
              context,
              labelText: 'الكود',
              hintText: 'ABCD2345',
            ),
          ),
          SizedBox(height: context.spacing.sm),
          Text(
            // «بعدين» مش خيار محايد: من غير تفعيل، البحث عن مستخدم
            // بيرجع صفر نتايج وبدء محادثة أو مجموعة بيفشل. بنقول ده صريح
            // بدل ما المستخدم يدوس ويقع في شاشة معطّلة وهو مش فاهم.
            'لحد ما تفعّل الكود، مش هتقدر تبدأ محادثة أو تعمل مجموعة. '
            'تقدر تدخله من الإعدادات في أي وقت.',
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.accentGold,
              height: 1.5,
            ),
          ),
          SizedBox(height: context.spacing.xs),
          Text(
            // «الكود لكل محادثة ولا مرة واحدة؟» كان سؤال مفتوح. الحقيقة:
            // بيتفعّل مرة واحدة على الحساب، وبعدها تقدر تبدأ محادثات.
            'الكود بيتفعّل مرة واحدة على حسابك. بعد كده تقدر تبدأ محادثات '
            'من غير كود.',
            style: context.texts.bodySmall?.copyWith(
              color: context.colors.textSecondary,
              height: 1.5,
            ),
          ),
          if (_error != null) ...<Widget>[
            SizedBox(height: context.spacing.sm),
            settingsErrorBar(context, _error!),
          ],
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: _busy ? null : () => widget.onDone(false),
          style: TextButton.styleFrom(
            minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
            foregroundColor: context.colors.primary,
          ),
          child: const Text('بعدين'),
        ),
        settingsPrimaryButton(
          context,
          label: 'تفعيل',
          loading: _busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}
