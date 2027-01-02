import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'dart:async';

import '../../config/features.dart';
import '../../data/auth_service.dart';
import '../../data/crash_reporting.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/design.dart';
import '../settings/settings_widgets.dart';

/// استرجاع كلمة السر بكود على الإيميل — خطوتين في نفس الشيت.
///
/// من غيرها: أي حد نسي الباسورد كان مقفول برّه التطبيق للأبد.
class ForgotPasswordSheet extends StatefulWidget {
  const ForgotPasswordSheet({super.key, required this.auth, this.initialEmail});

  final AuthService auth;
  final String? initialEmail;

  @override
  State<ForgotPasswordSheet> createState() => _ForgotPasswordSheetState();
}

class _ForgotPasswordSheetState extends State<ForgotPasswordSheet> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();

  bool _codeSent = false;
  bool _busy = false;
  bool _done = false;
  String? _error;
  String? _info;

  /// عدد مرات فشل إرسال الكود في الشيت ده — بعد فشلين بنعرض مسار اللينك.
  int _sendFailures = 0;

  /// اتحقق من الكود جوّه الشيت ده؟ بيتحط true بعد أول تحقق ناجح بس.
  ///
  /// مش `_hasSession`: الجلسة ممكن تكون موجودة من قبل ما الشيت يتفتح،
  /// وساعتها التحقق كان بيتبعت من غير ما يحصل.
  bool _verified = false;

  /// ثواني قبل ما يبقى مسموح يطلب كود جديد.
  ///
  /// من غيرها: الزرار كان بيبعت كود كل مرة يتضغط، والسيرفر بيرد بحد
  /// الإرسال — يعني المستخدم كان بيقفل الباب على نفسه برسايل زيادة.
  int _resendIn = 0;
  Timer? _resendTimer;

  static const int resendCooldownSeconds = 60;

  /// تباعد أرقام الكود: ٦ أرقام ملزوقة في بعضها بتتقرأ غلط.
  static const double codeLetterSpacing = 4;

  @override
  void initState() {
    super.initState();
    final email = widget.initialEmail?.trim();
    if (email != null && email.isNotEmpty) _email.text = email;
  }


  @override
  void dispose() {
    _resendTimer?.cancel();
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  void _startCooldown() {
    _resendTimer?.cancel();
    _resendIn = resendCooldownSeconds;
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendIn = _resendIn > 0 ? _resendIn - 1 : 0;
      });
      if (_resendIn == 0) timer.cancel();
    });
  }

  /// فشلين ورا بعض مش نت لحظي: معناهم إن سيرفر الإيميل نفسه مش بيبعت.
  /// اللينك بيتبعت بنفس السيرفر بس بقالب مختلف وبيفتح من المتصفح، فبيبقاله
  /// فرصة لما قالب الكود أو التحويل لشاشته يبقوا هما المشكلة.
  bool get _showLinkFallback => passwordResetWithLink && _sendFailures >= 2;

  Future<void> _sendCode({bool resend = false}) async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'اكتب الإيميل اللي سجلت بيه');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.auth.sendPasswordResetCode(email);
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _sendFailures = 0;
        // محايد: السيرفر بيرجّع نجاح حتى لو الإيميل مش متسجل، فمينفعش
        // نقول «اتبعت على …» — ده بيأكد إن الإيميل ده مسجل.
        _info = resend ? AuthService.recoveryNeutral : null;
        if (resend) _code.text = '';
      });
      _startCooldown();
    } catch (e, stack) {
      // الخطأ بيتسجل للتشخيص قبل ما يتحوّل لرسالة عربية: الرسالة اللي
      // المستخدم بيشوفها مش بتقول للسيرفر إيه اللي رفض.
      _recordFailure('reset_send_code', e, stack);
      if (mounted) {
        setState(() {
          _sendFailures++;
          _error = AuthService.recoveryError(e);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// المسار البديل: لينك استرجاع على نفس الإيميل (بيتفتح من المتصفح).
  Future<void> _sendLink() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'اكتب الإيميل اللي سجلت بيه');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      await widget.auth.sendPasswordResetLink(email);
      if (!mounted) return;
      setState(() {
        // صياغة محايدة: Supabase بيرجّع نجاح حتى لو إرسال الإيميل فشل.
        _info = 'لو الإيميل ده مسجل، هيوصلك لينك — افتحه من المتصفح وغيّر '
            'كلمة السر من هناك.';
      });
    } catch (e, stack) {
      _recordFailure('reset_send_link', e, stack);
      if (mounted) setState(() => _error = AuthService.recoveryError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// تسجيل فشل الاسترجاع في Crashlytics كـnon-fatal.
  ///
  /// بيتسجل نوع العملية ونص الخطأ بس — مفيش إيميل ولا كود ولا باسورد.
  /// نص الخطأ بيتنقّح من أي عنوان إيميل قبل ما يتسجل، لأن رسايل SMTP
  /// ساعات بترجّع عنوان المستلم جوّاها.
  void _recordFailure(String operation, Object error, StackTrace stack) {
    CrashReporting.recordUnexpected(
      _DiagnosticError(operation, _withoutEmail(error)),
      stack,
      reason: 'password_reset',
      stage: operation,
    );
  }

  static final RegExp _emailPattern = RegExp(r'[^\s@<>]+@[^\s@<>]+');

  static String _withoutEmail(Object error) =>
      error.toString().replaceAll(_emailPattern, '<email>');

  /// لصق الكود من الحافظة: الأرقام بس، وأول ٦.
  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits = (data?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (!mounted || digits.isEmpty) return;
    setState(() {
      _code.text = digits.length > 6 ? digits.substring(0, 6) : digits;
      _error = null;
    });
  }

  /// هل فيه جلسة دلوقتي؟ (التحقق من الكود بينشئ واحدة.)
  bool get _hasSession {
    try {
      return widget.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    final password = _password.text;
    if (code.length < 6) {
      setState(() => _error = 'الكود ٦ أرقام');
      return;
    }
    if (password.length < kMinPasswordLength) {
      setState(() => _error =
          'كلمة السر الجديدة $kMinPasswordLength حروف على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // التحقق مرة واحدة بس. الكود بيتحرق لحظة ما يتحقق، فلو
      // updatePassword فشلت بعدها (باسورد ضعيف، أو نفس الباسورد القديم)
      // إعادة المحاولة كانت بتتحقق تاني وترجع «الكود غلط» وهو صح.
      // [_verified] بيتحط بعد نجاح التحقق بس، فإعادة المحاولة بتكمّل
      // على الجلسة اللي التحقق عملها.
      if (!_verified) {
        await widget.auth.verifyPasswordResetCode(
          email: _email.text.trim(),
          code: code,
        );
        _verified = true;
      }
      await widget.auth.updatePassword(password);
      if (!mounted) return;
      setState(() => _done = true);
    } catch (e, stack) {
      _recordFailure('reset_confirm', e, stack);
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        // الشيت: card، زوايا علوية r24، حد علوي ذهبي، وظل عائم.
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: const BorderRadiusDirectional.vertical(
            top: Radius.circular(Radii.r24),
          ),
          border: Border(
            top: BorderSide(
              color: context.colors.accentGoldBorder,
              width: Sizes.borderWidth,
            ),
          ),
          boxShadow: context.shadows.floating,
        ),
        child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          Space.u20,
          Space.u16,
          Space.u20,
          MediaQuery.of(context).viewInsets.bottom + Space.u16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // مقبض السحب 40×4.
            Center(
              child: Container(
                width: Sizes.sheetHandleWidth,
                height: Sizes.sheetHandleHeight,
                margin: const EdgeInsetsDirectional.only(bottom: Space.u12),
                decoration: BoxDecoration(
                  color: context.colors.border,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
              ),
            ),
            Text(
              'نسيت كلمة السر',
              style: context.typography.dialogTitle.copyWith(
                color: context.colors.textPrimary,
              ),
            ),
            SizedBox(height: context.spacing.sm),
            if (_done) ...<Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.check_circle_outline,
                    size: Sizes.iconXl,
                    color: context.colors.success,
                  ),
                  SizedBox(width: context.spacing.sm),
                  Expanded(
                    child: Text(
                      // التحقق من الكود بيعمل جلسة، فالمستخدم بقى داخل خلاص.
                      // قبل كده كانت الرسالة بتقوله «ادخل بالباسورد الجديد»
                      // وهو فعلاً داخل، وده كان بيلخبطه.
                      _hasSession
                          ? 'اتغيرت، وانت داخل على حسابك دلوقتي.'
                          : 'اتغيرت. ادخل بكلمة السر الجديدة.',
                      style: context.typography.body.copyWith(
                        color: context.colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(height: context.spacing.lg),
              settingsPrimaryButton(
                context,
                label: 'تمام',
                onPressed: () => Navigator.of(context).pop(),
              ),
            ] else if (!_codeSent) ...<Widget>[
              Text(
                'هنبعت كود ٦ أرقام على إيميلك، وتكتبه هنا مع كلمة السر الجديدة.',
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              SizedBox(height: context.spacing.md),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                style: context.typography.body,
                decoration: settingsFieldDecoration(
                  context,
                  labelText: 'الإيميل',
                ),
              ),
              if (_error != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                settingsErrorBar(context, _error!),
              ],
              if (_info != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                Text(
                  _info!,
                  style: context.texts.bodySmall
                      ?.copyWith(color: context.colors.primary),
                ),
              ],
              SizedBox(height: context.spacing.lg),
              _PrimaryButton(
                label: 'ابعت الكود',
                busyLabel: 'بيبعت الكود...',
                loading: _busy,
                onPressed: () => _sendCode(),
              ),
              if (_showLinkFallback) ...<Widget>[
                SizedBox(height: context.spacing.xs),
                TextButton(
                  onPressed: _busy ? null : _sendLink,
                  style: TextButton.styleFrom(
                    foregroundColor: context.colors.textSecondary,
                  ),
                  child: Text(
                    'ابعتلي لينك بدل الكود',
                    style: context.texts.bodySmall,
                  ),
                ),
              ],
            ] else ...<Widget>[
              // محايد زي [AuthService.recoveryNeutral]: Supabase بيرجّع نجاح
              // لإيميل مش متسجل كمان، فالنص مايقولش إن الإيميل ده متسجل.
              Text(
                'لو الإيميل ده متسجل عندنا، هيوصلك كود ٦ أرقام. '
                'لو مش لاقيه، بص في مجلد الرسايل غير المرغوبة.',
                style: context.texts.bodySmall,
              ),
              SizedBox(height: context.spacing.md),
              // الحقل RTL زي حقل الباسورد اللي تحته عشان اللابلين يقعوا
              // على نفس الجهة؛ الكود أرقام لوحده والأرقام ترتيبها سليم في
              // النص العربي، فمفيش داعي لعزل الاتجاه كله.
              //
              // زر اللصق برّه الحقل (مش suffixIcon): الأيقونة جوّه الحقل
              // بتطوّل حدوده، واللابل العائم بيقع ساعتها فوق الأرقام نفسها.
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _code,
                      keyboardType: TextInputType.number,
                      autofillHints: const <String>[AutofillHints.oneTimeCode],
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      style: context.typography.body.copyWith(
                        letterSpacing: codeLetterSpacing,
                      ),
                      decoration: settingsFieldDecoration(
                        context,
                        labelText: 'الكود',
                      ),
                    ),
                  ),
                  SizedBox(width: context.spacing.sm),
                  // الكود بيوصل في رسالة/واتساب كتير، والكتابة اليدوية
                  // لستة أرقام من غير لصق بتغلط.
                  TextButton(
                    onPressed: _busy ? null : _pasteCode,
                    style: TextButton.styleFrom(
                      foregroundColor: context.colors.textSecondary,
                      minimumSize: const Size(56, Sizes.touchTargetMin),
                    ),
                    child: Text('لصق', style: context.texts.labelMedium),
                  ),
                ],
              ),
              SizedBox(height: context.spacing.md),
              TextField(
                controller: _password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: settingsFieldDecoration(
                  context,
                  labelText: 'كلمة السر الجديدة',
                ),
              ),
              if (_error != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                settingsErrorBar(context, _error!),
              ],
              SizedBox(height: context.spacing.lg),
              _PrimaryButton(
                label: 'غيّر كلمة السر',
                busyLabel: 'بيغيّر...',
                loading: _busy,
                onPressed: _confirm,
              ),
              if (_info != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                Text(
                  _info!,
                  style: context.texts.bodySmall
                      ?.copyWith(color: context.colors.primary),
                ),
              ],
              TextButton(
                onPressed: _busy || _resendIn > 0
                    ? null
                    : () => _sendCode(resend: true),
                child: Text(
                  _resendIn > 0
                      ? 'ابعت تاني بعد ${Ar.number(_resendIn)} ثانية'
                      : 'ماجاتليش — ابعت تاني',
                ),
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}

/// الزرار الأساسي في الشيت بلون الثيم الأساسي بدل الذهبي الفاقع.
///
/// نفس مقاس [settingsPrimaryButton] (48، r12) عشان الشيت يفضل متسق، بس
/// الخلفية `primary` في الخطوتين مع بعض: الذهبي هنا كان بيشد العين
/// لعملية جانبية، والسبينر بيقول إن الطلب في السكة بدل ما الزرار يبهت
/// لرمادي.
class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({
    required this.label,
    required this.busyLabel,
    required this.loading,
    required this.onPressed,
  });

  final String label;
  final String busyLabel;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    return Pressable(
      enabled: enabled,
      child: FilledButton(
        onPressed: enabled ? onPressed : null,
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
          backgroundColor: context.colors.primary,
          foregroundColor: context.colors.onPrimary,
          // التعطيل الموحّد: كارت + نص معطّل (كان أخضر زي الشغّال،
          // فالزرار المعطّل كان بيبان جاهز للدوس).
          disabledBackgroundColor: context.colors.card,
          disabledForegroundColor: context.colors.textDisabled,
          textStyle: context.texts.labelLarge?.merge(context.typography.button),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.r12),
          ),
        ),
        child: loading
            ? Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  SizedBox(
                    width: Sizes.iconMd,
                    height: Sizes.iconMd,
                    child: CircularProgressIndicator(
                      strokeWidth: Sizes.focusBorderWidth,
                      color: context.colors.onPrimary,
                    ),
                  ),
                  SizedBox(width: context.spacing.sm),
                  Text(busyLabel),
                ],
              )
            : Text(label),
      ),
    );
  }
}

/// خطأ منقّح للتشخيص: اسم العملية ونص الخطأ بس.
class _DiagnosticError implements Exception {
  const _DiagnosticError(this.operation, this.text);

  final String operation;
  final String text;

  @override
  String toString() => '$operation: $text';
}
