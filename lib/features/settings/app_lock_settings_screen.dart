import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';
import 'package:flutter/services.dart';

import '../../data/app_lock_service.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// إعدادات قفل التطبيق.
///
/// كل اللي هنا بيتحفظ على الجهاز (`AppLockService`)، لأن القفل بيخص الجهاز
/// نفسه مش الحساب: نفس الحساب على تليفون تاني له رقمه السري الخاص.
class AppLockSettingsScreen extends StatefulWidget {
  const AppLockSettingsScreen({super.key});

  @override
  State<AppLockSettingsScreen> createState() => _AppLockSettingsScreenState();
}

class _AppLockSettingsScreenState extends State<AppLockSettingsScreen> {
  final AppLockService _service = AppLockService.instance;

  @override
  void initState() {
    super.initState();
    unawaited(_service.refreshBiometricAvailability());
  }

  @override
  void dispose() {
    // فحص البصمة ممكن يكون لسه مستني: من غير الإلغاء ده مهلة الـ٢ ثانية
    // بتفضل شغّالة بعد ما الشاشة تقفل (وتفضل «مؤقت معلّق» في الاختبارات).
    _service.cancelBiometricProbe();
    super.dispose();
  }

  Future<void> _toggleLock(bool next) async {
    if (next) {
      final pin = await _askNewPin(context);
      if (pin == null) return;
      await _service.enableWithPin(pin);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('قفل التطبيق اتفعّل. الرقم السري محفوظ على الجهاز.'),
      ));
      return;
    }
    final pin = await _askPin(context, title: 'اكتب الرقم السري');
    if (pin == null) return;
    if (!await _service.verifyPin(pin)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم غلط — القفل فضل شغال.')),
      );
      return;
    }
    await _service.disableLock();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('قفل التطبيق اتقفل.')),
      );
    }
  }

  Future<void> _changePin() async {
    final current = await _askPin(context, title: 'الرقم السري الحالي');
    if (current == null) return;
    if (!await _service.verifyPin(current)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرقم الحالي غلط.')),
      );
      return;
    }
    if (!mounted) return;
    final next = await _askNewPin(context);
    if (next == null) return;
    await _service.changePin(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('الرقم السري اتغيّر.')),
    );
  }

  Future<void> _toggleBiometric(bool next) async {
    if (next) {
      final ok = await _service.refreshBiometricAvailability();
      if (!ok) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text(
              'مفيش بصمة متسجلة على الجهاز. سجّلها من إعدادات أندرويد الأول.'),
        ));
        return;
      }
      // تأكيد بالبصمة نفسها قبل ما نفعّلها: لو البصمة مش بتشتغل، المستخدم
      // بيكتشفها هنا مش وهو مقفول بره التطبيق.
      final result = await _service.unlockWithBiometrics();
      if (!mounted) return;
      if (result.isSuccess) {
        await _service.setBiometricEnabled(true);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('البصمة مفتحتش. جرّب تاني.')),
      );
      return;
    }
    await _service.setBiometricEnabled(false);
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('قفل التطبيق', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                const SettingsSectionLabel('القفل'),
                SettingsCard(children: <Widget>[
                  ValueListenableBuilder<bool>(
                    valueListenable: _service.enabled,
                    builder: (context, on, _) => SettingsSwitchTile(
                      icon: Icons.lock_outline,
                      title: 'قفل التطبيق',
                      subtitle: on
                          ? 'محتاج رقم سري أو بصمة عشان يفتح'
                          : 'اتقفل برقم سري (أو بصمة) قبل ما أي حد يفتحه',
                      value: on,
                      onChanged: _toggleLock,
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _service.enabled,
                    builder: (context, on, _) => SettingsTile(
                      icon: Icons.pin_outlined,
                      title: 'الرقم السري',
                      subtitle: 'غيّر الرقم السري',
                      showChevron: on,
                      onTap: on ? _changePin : null,
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: _service.enabled,
                    builder: (context, on, _) => ValueListenableBuilder<bool>(
                      valueListenable: _service.biometricAvailable,
                      builder: (context, available, __) =>
                          ValueListenableBuilder<bool>(
                        valueListenable: _service.biometricEnabled,
                        builder: (context, bioOn, ___) => SettingsSwitchTile(
                          icon: Icons.fingerprint,
                          title: 'فتح بالبصمة',
                          subtitle: !on
                              ? 'بيشتغل لما القفل يتفعّل'
                              : (available
                                  ? 'بصمة إيدك تفتح التطبيق من غير رقم'
                                  : 'مفيش بصمة متسجلة على الجهاز'),
                          value: bioOn && on,
                          onChanged: on && available ? _toggleBiometric : null,
                        ),
                      ),
                    ),
                  ),
                ]),
                const SettingsSectionLabel('فترة السماح'),
                SettingsCard(children: <Widget>[
                  for (final option in AppLockService.graceOptions)
                    ValueListenableBuilder<Duration>(
                      valueListenable: _service.grace,
                      builder: (context, current, _) =>
                          SettingsRadioTile<Duration>(
                        value: option,
                        groupValue: current,
                        title: AppLockService.graceLabel(option),
                        subtitle: option == Duration.zero
                            ? 'بيقفل أول ما تسيب التطبيق'
                            : 'لو رجعت قبل ما تخلص، مش هيسألك تاني',
                        onSelected: (picked) => _service.setGrace(picked),
                      ),
                    ),
                ]),
                Padding(
                  padding: EdgeInsetsDirectional.fromSTEB(
                    context.spacing.xl,
                    context.spacing.lg,
                    context.spacing.xl,
                    0,
                  ),
                  child: Text(
                    'القفل بيفضل شغال حتى لو التطبيق اتقفل أو النظام قتله. لو نسيت الرقم السري، '
                    'شاشة القفل فيها «نسيت الرقم السري؟» وتفتحها بكلمة سر حسابك — محادثاتك مش بتتمسح.',
                    style: context.texts.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// حوار إدخال الرقم السري الحالي.
Future<String?> _askPin(BuildContext context, {required String title}) {
  return showAppDialog<String>(
    context: context,
    builder: (_) => _PinDialog(title: title),
  );
}

/// الحوار بيملك الـcontroller بتاعه: قبل كده كان بيتعمل في الدالة وعمره
/// ما بيتشال، وكان لو اتشال بدري الحقل بيفضل شايله لحد ما الحوار يقفل.
class _PinDialog extends StatefulWidget {
  const _PinDialog({required this.title});

  final String title;

  @override
  State<_PinDialog> createState() => _PinDialogState();
}

class _PinDialogState extends State<_PinDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      // قارئ الشاشة كان بيعلن «••••» كاسم للخانة (الـhint المخفي). الاسم
      // المعلن بقى «الرقم السري»، والنقط فضلت كإرشاد بصري زي ما هي.
      content: Semantics(
        label: 'الرقم السري',
        child: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: true,
        textDirection: TextDirection.ltr,
        keyboardType: TextInputType.number,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(AppLockService.maxPinLength),
        ],
        decoration: InputDecoration(
          // فوق تكبير 1.6 نقط الرقم السري بتتقص، فبنشيل الكلمة الإرشادية.
          hintText: settingsHintText(context, '••••'),
        ),
        onSubmitted: (value) => Navigator.of(context).pop(value),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        AppFilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('تأكيد'),
        ),
      ],
    );
  }
}

/// حوار رقم سري جديد + تأكيده.
Future<String?> _askNewPin(BuildContext context) {
  return showAppDialog<String>(
    context: context,
    builder: (context) => const _NewPinDialog(),
  );
}

class _NewPinDialog extends StatefulWidget {
  const _NewPinDialog();

  @override
  State<_NewPinDialog> createState() => _NewPinDialogState();
}

class _NewPinDialogState extends State<_NewPinDialog> {
  final TextEditingController _first = TextEditingController();
  final TextEditingController _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _first.text;
    if (pin.length < AppLockService.minPinLength) {
      setState(() => _error =
          'الرقم السري لازم ${AppLockService.minPinLength} أرقام على الأقل.');
      return;
    }
    if (pin != _second.text) {
      setState(() => _error = 'الرقمين مش زي بعض.');
      return;
    }
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('رقم سري جديد'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TextField(
            controller: _first,
            autofocus: true,
            obscureText: true,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(AppLockService.maxPinLength),
            ],
            decoration: InputDecoration(
              labelText: 'الرقم السري',
              // الحد الأدنى معلن قبل المحاولة بدل ما المستخدم يكتب ٣ أرقام
              // ويكتشف بعد الضغط. الرقم من `minPinLength` نفسه.
              helperText:
                  '${AppLockService.minPinLength} أرقام على الأقل',
            ),
          ),
          TextField(
            controller: _second,
            obscureText: true,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.number,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(AppLockService.maxPinLength),
            ],
            decoration: const InputDecoration(labelText: 'تأكيد الرقم'),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null)
            Padding(
              padding: EdgeInsets.only(top: context.spacing.sm),
              child: Text(
                _error!,
                style: context.texts.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        AppFilledButton(onPressed: _submit, child: const Text('حفظ')),
      ],
    );
  }
}
