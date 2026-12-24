import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:flutter/services.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';
import '../../theme/tokens.dart';
import '../../design/numerals.dart';

/// قاعدة اسم المستخدم: التغيير مرة كل أسبوعين.
///
/// نفس الرقم متكرر على السيرفر في دالة `change_username` (patch_082).
/// هنا للعرض بس: السيرفر هو اللي بيرفض، والواجهة بتقول للمستخدم فاضل
/// قد إيه قبل ما يحاول أصلًا — بدل ما يكتب الاسم وياخد رفض في الآخر.
const Duration kUsernameChangeCooldown = Duration(days: 14);

/// صيغة اسم المستخدم: نفس الصيغة اللي على السيرفر وفي شاشة إكمال البروفايل.
const int kUsernameMinLength = 3;
const int kUsernameMaxLength = 20;
final RegExp kUsernamePattern =
    RegExp('^[a-z0-9_]{$kUsernameMinLength,$kUsernameMaxLength}\$');

/// حوار تغيير اسم المستخدم.
///
/// بيرجّع الاسم الجديد لما يتغيّر فعلًا على السيرفر، و`null` لو المستخدم
/// قفل الحوار أو لسه في فترة الانتظار.
Future<String?> showChangeUsernameDialog({
  required BuildContext context,
  required ChatRepository repository,
  required String current,
}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => _ChangeUsernameDialog(
        repository: repository,
        current: current,
      ),
    );

class _ChangeUsernameDialog extends StatefulWidget {
  const _ChangeUsernameDialog({
    required this.repository,
    required this.current,
  });

  final ChatRepository repository;
  final String current;

  @override
  State<_ChangeUsernameDialog> createState() => _ChangeUsernameDialogState();
}

class _ChangeUsernameDialogState extends State<_ChangeUsernameDialog> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.current);

  bool _loading = true;
  bool _busy = false;
  DateTime? _changedAt;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    DateTime? changedAt;
    try {
      changedAt = await widget.repository.usernameChangedAt();
    } catch (_) {
      // مفيش معلومة عن آخر تغيير (الشبكة أو الدالة): منمنعش المستخدم
      // بسببها — السيرفر لسه بيرفض لو الميعاد ما جاش.
      changedAt = null;
    }
    if (!mounted) return;
    setState(() {
      _changedAt = changedAt;
      _loading = false;
    });
  }

  /// باقي كام يوم على الميعاد المسموح. `null` = يقدر يغيّره دلوقتي.
  int? get _daysLeft {
    final changedAt = _changedAt;
    if (changedAt == null) return null;
    final next = changedAt.add(kUsernameChangeCooldown);
    final left = next.difference(DateTime.now());
    if (left <= Duration.zero) return null;
    return (left.inSeconds / Duration.secondsPerDay).ceil();
  }

  Future<void> _save() async {
    final value = _controller.text.trim().toLowerCase();
    if (!kUsernamePattern.hasMatch(value)) {
      setState(() => _error =
          'اسم المستخدم من ${Ar.number(kUsernameMinLength)} لـ '
          '${Ar.number(kUsernameMaxLength)} حرف: '
          'حروف إنجليزي وأرقام و _ بس');
      return;
    }
    if (value == widget.current.toLowerCase()) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // الفحص ده تحسين بس — قيد التفرد على السيرفر هو الحكم.
      final free = await widget.repository.isUsernameFree(value);
      if (!free) {
        if (mounted) {
          setState(() {
            _error = 'الاسم ده محجوز، جرّب غيره.';
            _busy = false;
          });
        }
        return;
      }
      await widget.repository.changeUsername(value);
      if (mounted) Navigator.of(context).pop(value);
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      // حوار 460 بـr20 وحد ذهبي.
      backgroundColor: context.colors.card,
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
        'اسم المستخدم',
        style: context.typography.dialogTitle.copyWith(
          color: context.colors.textPrimary,
        ),
      ),
      content: _content(context),
      actions: _actions(context),
    );
  }

  Widget _content(BuildContext context) {
    if (_loading) {
      return const SizedBox(
        height: 64,
        child: Center(
          child: SizedBox(
            height: 22,
            width: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }

    final daysLeft = _daysLeft;
    if (daysLeft != null) {
      return Text(
        'اسم المستخدم بيتغيّر مرة كل أسبوعين. '
        'باقي ${Ar.number(daysLeft)} يوم وتقدر تغيّره.',
        style: context.texts.bodyMedium,
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          'أصحابك بيلاقوك بالاسم ده. اختر اسم تحبه — التغيير مسموح مرة كل '
          'أسبوعين.',
          style: context.texts.bodySmall,
        ),
        const SizedBox(height: Space.u12),
        ArabicCountedField(
          controller: _controller,
          autofocus: true,
          maxLength: kUsernameMaxLength,
          labelText: 'اسم المستخدم',
          prefixText: '@',
          textDirection: TextDirection.ltr,
          enableSuggestions: false,
          inputFormatters: <TextInputFormatter>[
            FilteringTextInputFormatter.allow(RegExp('[a-zA-Z0-9_]')),
          ],
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
        ),
        const SizedBox(height: Space.u4),
        Text(
          'حروف إنجليزي وأرقام و _ بس، من '
          '${Ar.number(kUsernameMinLength)} لـ '
          '${Ar.number(kUsernameMaxLength)} حرف.',
          style: context.texts.bodySmall?.copyWith(
            color: context.colors.textSecondary,
          ),
        ),
        if (_error != null) ...<Widget>[
          const SizedBox(height: Space.u8),
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style:
                  context.texts.bodySmall?.copyWith(color: context.colors.danger),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _actions(BuildContext context) {
    if (_loading) return <Widget>[];
    if (_daysLeft != null) {
      return <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('تمام'),
        ),
      ];
    }
    return <Widget>[
      TextButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(),
        style: TextButton.styleFrom(
          minimumSize: const Size(Sizes.touchTargetMin, Sizes.touchTargetMin),
          foregroundColor: context.colors.textSecondary,
        ),
        child: const Text('إلغاء'),
      ),
      settingsPrimaryButton(
        context,
        label: 'حفظ',
        loading: _busy,
        // الحوار بيحط الأزرار في OverflowBar: عرض طبيعي عشان «إلغاء»
        // يفضل جنبه بدل ما يتقص.
        expand: false,
        onPressed: _save,
      ),
    ];
  }
}
