import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/app_lock_service.dart';
import '../../data/auth_service.dart';
import '../../design/app_design.dart';
import '../../design/numerals.dart';
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../core/haptics/app_haptics.dart';

/// شاشة القفل: رقم سري، وبصمة لو مفعّلة، ومسار استرجاع واضح.
///
/// الشاشة دي بتتبني فوق التطبيق كله من `AppLockGate` — مش route — عشان
/// تظهر قبل أي محتوى حتى لو التطبيق اتفتح من إشعار أو من رابط.
class AppLockScreen extends StatefulWidget {
  const AppLockScreen({super.key});

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final TextEditingController _pin = TextEditingController();

  String? _error;
  bool _checking = false;
  int _cooldown = 0;
  Timer? _cooldownTimer;
  bool _recovering = false;
  bool _biometricTried = false;

  @override
  void initState() {
    super.initState();
    final service = AppLockService.instance;
    _cooldown = service.cooldownSeconds;
    if (_cooldown > 0) _startCooldown();
    // البصمة أول ما الشاشة تظهر: ده اللي المستخدم مستنيه لما يفتح التطبيق.
    if (service.biometricEnabled.value && service.biometricAvailable.value) {
      WidgetsBinding.instance
          .addPostFrameCallback((_) => _tryBiometrics(auto: true));
    }
  }

  @override
  void dispose() {
    _cooldownTimer?.cancel();
    _pin.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) { // design-lint: ok — عدّاد قفل، مش حركة
      if (!mounted) {
        timer.cancel();
        return;
      }
      final left = AppLockService.instance.cooldownSeconds;
      setState(() => _cooldown = left);
      if (left <= 0) timer.cancel();
    });
  }

  /// [auto] = النداء التلقائي أول ما الشاشة تفتح. لما المستخدم يدوس زرار
  /// البصمة بنفسه، لازم نحاول تاني — قبل كده كان الزرار بيموت بعد أول
  /// محاولة (ولو المستخدم لغى بصمته مرة، مفيش طريقة يجرّب تاني).
  Future<void> _tryBiometrics({bool auto = false}) async {
    if (_checking) return;
    if (auto) {
      if (_biometricTried) return;
      _biometricTried = true;
    }
    final result = await AppLockService.instance.unlockWithBiometrics();
    if (!mounted) return;
    if (result.isSuccess) {
      _onUnlocked();
      return;
    }
    if (result.status == UnlockStatus.unavailable) {
      setState(
          () => _error = 'البصمة مش متاحة على الجهاز ده دلوقتي. اكتب الرقم السري.');
    }
  }

  void _onUnlocked() {
    // الشاشة بتتشال من `AppLockGate` أول ما الحالة تتغيّر.
    if (!mounted) return;
    setState(() {
      _checking = false;
      _error = null;
      _pin.clear();
    });
  }

  Future<void> _submitPin(String pin) async {
    if (_checking || _cooldown > 0) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final result = await AppLockService.instance.unlockWithPin(pin);
    if (!mounted) return;
    if (result.isSuccess) {
      _onUnlocked();
      return;
    }
    if (result.status == UnlockStatus.cooldown) {
      setState(() {
        _checking = false;
        _cooldown = result.waitSeconds;
        _error = 'محاولات كتير. استنى شوية وجرّب تاني.';
        _pin.clear();
      });
      _startCooldown();
      return;
    }
    AppHaptics.trigger(AppHaptic.medium);
    setState(() {
      _checking = false;
      _pin.clear();
      final left = result.attemptsLeft;
      _error = left > 0
          ? 'الرقم غلط. فاضل ${Ar.number(left)} محاولات.'
          : 'الرقم غلط. المحاولات الجاية بتبقى بعد شوية.';
    });
  }

  void _append(String digit) {
    if (_checking || _cooldown > 0) return;
    if (_pin.text.length >= AppLockService.maxPinLength) return;
    setState(() {
      _pin.text = _pin.text + digit;
      _error = null;
    });
    AppHaptics.trigger(AppHaptic.selection);
  }

  void _backspace() {
    if (_pin.text.isEmpty) return;
    setState(() {
      _pin.text = _pin.text.substring(0, _pin.text.length - 1);
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final service = AppLockService.instance;
    return Scaffold(
      backgroundColor: context.colors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[
                    service.biometricEnabled,
                    service.biometricAvailable,
                  ]),
                  builder: (context, _) {
                    final canBiometric =
                        service.biometricEnabled.value &&
                            service.biometricAvailable.value;
                    return Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        SizedBox(height: context.spacing.xl),
                        const AppLogo(size: 44),
                        SizedBox(height: context.spacing.sm),
                        Text(
                          'رسايل',
                          style: context.typography.meta.copyWith(
                            color: context.colors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: context.spacing.sm),
                        Container(
                          width: Space.u64,
                          height: Space.u64,
                          decoration: BoxDecoration(
                            color: context.colors.accentGoldSubtle,
                            borderRadius: BorderRadius.circular(Radii.r20),
                            border: Border.all(
                              color: context.colors.accentGoldBorder,
                              width: Sizes.borderWidth,
                            ),
                          ),
                          child: Icon(
                            Icons.lock_outline_rounded,
                            size: Sizes.iconXxl,
                            color: context.colors.accentGold,
                          ),
                        ),
                        SizedBox(height: context.spacing.lg),
                        Text(
                          _recovering ? 'استرجاع القفل' : 'رسايل مقفول',
                          style: context.typography.pageTitle.copyWith(
                            color: context.colors.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: context.spacing.xs),
                        Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: context.spacing.xl),
                          child: Text(
                            _recovering
                                ? 'اكتب كلمة سر حسابك عشان تفتح التطبيق من غير الرقم السري. محادثاتك هتفضل زي ما هي.'
                                : 'اكتب الرقم السري عشان تفتح التطبيق',
                            textAlign: TextAlign.center,
                            style: context.typography.subtitle
                                .copyWith(color: context.colors.textSecondary),
                          ),
                        ),
                        SizedBox(height: context.spacing.lg),
                        if (_recovering)
                          _RecoveryForm(
                            onCancel: () =>
                                setState(() => _recovering = false),
                            onRecovered: _onUnlocked,
                          )
                        else ...<Widget>[
                          _PinDots(length: _pin.text.length),
                          SizedBox(height: context.spacing.md),
                          SizedBox(
                            height: 40,
                            child: Center(
                              // liveRegion: «الرقم غلط» و«استنى ٣٠ ثانية»
                              // بيتغيّروا بعد ما المستخدم يدوس، ومفيش حاجة
                              // تانية على الشاشة بتقولها. من غير الإعلان ده
                              // المكفوف بيدوس ويفضل مستني من غير ما يعرف
                              // إن الرقم غلط ولا إنه في كولداون.
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  _cooldown > 0
                                      ? 'استنى ${Ar.number(_cooldown)} ثانية'
                                      : (_error ?? ''),
                                  textAlign: TextAlign.center,
                                  style: context.typography.caption.copyWith(
                                    color: _cooldown > 0 || _error != null
                                        ? context.colors.danger
                                        : context.colors.textDisabled,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (canBiometric) ...<Widget>[
                            TextButton.icon(
                              onPressed: () => _tryBiometrics(),
                              style: TextButton.styleFrom(
                                foregroundColor: context.colors.accentGold,
                                minimumSize: const Size(
                                  Sizes.touchTargetMin,
                                  Sizes.touchTargetMin,
                                ),
                              ),
                              icon: Icon(
                                Icons.fingerprint,
                                size: context.sizes.iconXl,
                                color: context.colors.accentGold,
                              ),
                              label: const Text('افتح بالبصمة'),
                            ),
                            SizedBox(height: context.spacing.xs),
                          ],
                          _Keypad(
                            enabled: _cooldown == 0 && !_checking,
                            onDigit: _append,
                            onBackspace: _backspace,
                            onDone: () => _submitPin(_pin.text),
                          ),
                        ],
                        SizedBox(height: context.spacing.xl),
                        if (!_recovering)
                          TextButton(
                            onPressed: () => setState(() {
                              _recovering = true;
                              _error = null;
                              _pin.clear();
                            }),
                            child: const Text('نسيت الرقم السري؟'),
                          ),
                        SizedBox(height: context.spacing.sm),
                      ],
                    );
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// نقط الرقم السري: عددها ثابت على أقصى طول، والمكتوب بيتعبّى.
class _PinDots extends StatelessWidget {
  const _PinDots({required this.length});

  final int length;

  @override
  Widget build(BuildContext context) {
    // عدد النقط = عدد الأرقام المكتوبة (وفاضي = ٤ نقط رمادية كتلميح).
    // مش بنعرض ٨ نقط على طول: المستخدم بيفتكر إنه لازم يكتب ٨ أرقام.
    final slots = length == 0 ? 4 : length;
    return Semantics(
      label: 'الرقم السري: $length أرقام',
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          for (var i = 0; i < slots; i++)
            Container(
              width: Space.u14,
              height: Space.u14,
              margin: const EdgeInsets.symmetric(horizontal: Space.u6),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < length ? context.colors.accentGold : null,
                border: i < length
                    ? null
                    : Border.all(
                        color: context.colors.border,
                        width: Sizes.ringSpread,
                      ),
              ),
            ),
        ],
      ),
    );
  }
}

/// لوحة أرقام كبيرة: الأزرار بتتلمس بسهولة، ومفيش حقل نص بيتفتح معاه
/// كيبورد النظام (الكيبورد بيغطي الشاشة وبيسمح بلصق أرقام من برّه).
class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.enabled,
    required this.onDigit,
    required this.onBackspace,
    required this.onDone,
  });

  final bool enabled;
  final void Function(String) onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    Widget key(String label,
        {VoidCallback? onTap, IconData? icon, String? semantics}) {
      return Expanded(
        child: Padding(
          padding: EdgeInsets.all(context.spacing.xs),
          child: SizedBox(
            height: Sizes.callButtonSize,
            child: Semantics(
              button: true,
              label: semantics ?? label,
              child: Material(
                color: context.colors.card,
                shape: CircleBorder(
                  side: BorderSide(
                    color: context.colors.border,
                    width: Sizes.borderWidth,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? onTap : null,
                  overlayColor: WidgetStatePropertyAll<Color>(
                    context.colors.pressedOverlay,
                  ),
                  child: Center(
                    child: icon != null
                        ? Icon(
                            icon,
                            size: context.sizes.iconLg,
                            color: context.colors.textPrimary,
                          )
                        : Text(
                            Ar.digits(label),
                            style: context.typography.pageTitle.copyWith(
                              color: context.colors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.spacing.xl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final row in const <List<String>>[
            <String>['1', '2', '3'],
            <String>['4', '5', '6'],
            <String>['7', '8', '9'],
          ])
            Row(
              children: <Widget>[
                for (final digit in row)
                  key(digit, onTap: () => onDigit(digit)),
              ],
            ),
          Row(
            children: <Widget>[
              key('',
                  icon: Icons.backspace_outlined,
                  semantics: 'مسح',
                  onTap: onBackspace),
              key('0', onTap: () => onDigit('0')),
              key('', icon: Icons.check, semantics: 'دخول', onTap: onDone),
            ],
          ),
        ],
      ),
    );
  }
}

/// استرجاع القفل بكلمة سر الحساب.
///
/// ليه كلمة سر الحساب؟ لأنها الحاجة الوحيدة اللي المستخدم بيعرفها ومش
/// متخزنة على الجهاز. الرقم السري نسيناه، والبصمة ممكن تكون مش متاحة.
/// التحقق بيحصل عند السيرفر، والتطبيق بيتأكد إن نفس الحساب هو اللي رجع
/// قبل ما يفتح — يعني حد لاقي الجهاز مش هيقدر يفتحه بكلمة سر حساب تاني.
class _RecoveryForm extends StatefulWidget {
  const _RecoveryForm({required this.onCancel, required this.onRecovered});

  final VoidCallback onCancel;
  final VoidCallback onRecovered;

  @override
  State<_RecoveryForm> createState() => _RecoveryFormState();
}

class _RecoveryFormState extends State<_RecoveryForm> {
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _recover() async {
    final auth = AuthService();
    final user = auth.currentUser;
    final email = user?.email;
    final password = _password.text;
    if (user == null || email == null || email.isEmpty) {
      setState(
          () => _error = 'مش قادرين نعرف إيميل الحساب. سجّل خروجك وادخل تاني.');
      return;
    }
    if (password.isEmpty) {
      setState(() => _error = 'اكتب كلمة سر الحساب الأول.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await auth.signIn(email, password);
      final after = auth.currentUser;
      if (after == null || after.id != user.id) {
        setState(() {
          _busy = false;
          _error = 'الحساب مختلف. جرّب تاني.';
        });
        return;
      }
      // فتح القفل بس — الرقم السري بيفضل زي ما هو لو المستخدم فاكره بعدين.
      await AppLockService.instance.unlockAfterReauth();
      if (mounted) widget.onRecovered();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = AuthService.arabicError(error);
      });
    }
  }

  Future<void> _signOutInstead() async {
    setState(() => _busy = true);
    try {
      // الخروج بيمسح بيانات الجلسة والكاش من الجهاز، فقفل بيفضل مقفول
      // على حساب مش موجود أصلاً مش منطقي — بنفكّه مع الخروج.
      await AppLockService.instance.disableLock();
      await AuthService().signOut();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'الخروج مكملش. جرّب تاني.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: context.spacing.xl),
      child: Column(
        children: <Widget>[
          TextField(
            controller: _password,
            obscureText: true,
            autofocus: true,
            enabled: !_busy,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _recover(),
            decoration: const InputDecoration(
              labelText: 'كلمة سر الحساب',
              prefixIcon: Icon(Icons.password),
            ),
          ),
          SizedBox(height: context.spacing.sm),
          SizedBox(
            height: 44,
            child: Center(
              child: Text(
                _error ?? '',
                textAlign: TextAlign.center,
                style: context.texts.bodySmall
                    ?.copyWith(color: Theme.of(context).colorScheme.error),
              ),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: AppFilledButton(
              onPressed: _busy ? null : _recover,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('افتح التطبيق'),
            ),
          ),
          TextButton(
            onPressed: _busy ? null : widget.onCancel,
            child: const Text('رجوع'),
          ),
          TextButton(
            onPressed: _busy ? null : _signOutInstead,
            child: const Text('تسجيل الخروج من الحساب'),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: context.spacing.sm),
            child: Text(
              'لو كلمة السر مش معاك، الخروج بيمسح بيانات الجلسة من الجهاز وترجع تدخل تاني.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

