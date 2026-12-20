import 'package:flutter/material.dart';

import '../../config/features.dart';
import '../../config/oauth.dart';
import '../../data/auth_service.dart';
import '../../theme/design_tokens.dart';
import 'forgot_password_sheet.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _displayName = TextEditingController();
  final _username = TextEditingController();

  bool _busy = false;
  bool _googleBusy = false;
  bool _isSignUp = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _displayName.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _google() async {
    if (_googleBusy) return;
    setState(() {
      _googleBusy = true;
      _error = null;
      _info = null;
    });
    try {
      final res = await widget.auth.signInWithGoogle();
      if (res == null) {
        // المستخدم قفل نافذة جوجل — مفيش خطأ نعرضه
        return;
      }
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _googleBusy = false);
    }
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });

    try {
      if (_isSignUp) {
        // قبل التسجيل: نتأكد إن الاسم متاح، وإلا auth بيرجّع خطأ غامض
        final free = await widget.auth.usernameAvailable(_username.text);
        if (!free) {
          if (mounted) {
            setState(() {
              _error = 'الاسم ده محجوز، اختار غيره.';
              _busy = false;
            });
          }
          return;
        }
        final res = await widget.auth.signUp(
          _email.text,
          _password.text,
          _displayName.text.isEmpty ? 'مستخدم' : _displayName.text,
          _username.text,
        );
        if (res.session == null && mounted) {
          setState(() {
            _info = 'اتعمل الحساب. لو الإيميل محتاج تأكيد، افتح اللينك اللي اتبعتلك وبعدين ادخل.';
            _isSignUp = false;
          });
        }
      } else {
        await widget.auth.signIn(_email.text, _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const CircleAvatar(
                    radius: 38,
                    backgroundColor: Tokens.accentCyanSoft,
                    child: Icon(
                      Icons.chat_bubble_rounded,
                      color: Tokens.accentCyan,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'رسايل',
                    textAlign: TextAlign.center,
                    style: Tokens.screenTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'شات بينك وبين أصحابك',
                    textAlign: TextAlign.center,
                    style: Tokens.caption,
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: _googleBusy || _busy ? null : _google,
                    icon: _googleBusy
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Tokens.accentCyan,
                            ),
                          )
                        : const Icon(Icons.account_circle_outlined, size: 22),
                    label: Text(
                      googleSignInConfigured
                          ? 'الدخول بجوجل'
                          : 'الدخول بجوجل (هيتظبط قريب)',
                    ),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(50),
                      foregroundColor: Tokens.accentCyan,
                      side: const BorderSide(color: Tokens.accentCyanBorder),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Tokens.rField),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      const Expanded(child: Divider(color: Tokens.borderSubtle)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: Tokens.s10),
                        child: Text('أو بالإيميل', style: Tokens.caption),
                      ),
                      const Expanded(child: Divider(color: Tokens.borderSubtle)),
                    ],
                  ),
                  const SizedBox(height: 18),

                  if (_isSignUp) ...[
                    TextFormField(
                      controller: _displayName,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(labelText: 'اسمك', hintText: 'الاسم اللي هيشوفوه'),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return 'اكتب اسمك';
                        if (v.trim().length > 40) return 'الاسم طويل أوي';
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _username,
                      textInputAction: TextInputAction.next,
                      textDirection: TextDirection.ltr,
                      decoration: const InputDecoration(
                        labelText: 'اليوزر',
                        hintText: 'abdullah_99',
                        prefixText: '@',
                      ),
                      validator: (v) {
                        final value = (v ?? '').trim().toLowerCase();
                        if (value.isEmpty) return 'اختار يوزر';
                        if (value.length < 3 || value.length > 24) return 'اليوزر من 3 لـ 24 حرف';
                        if (!RegExp(r'^[a-z0-9_]+$').hasMatch(value)) {
                          return 'حروف إنجليزي صغيرة وأرقام و _ بس';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],

                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'الإيميل', hintText: 'you@example.com'),
                    validator: (v) {
                      final value = (v ?? '').trim();
                      if (value.isEmpty) return 'اكتب الإيميل';
                      if (!value.contains('@') || !value.contains('.')) return 'الإيميل مش صحيح';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),

                  TextFormField(
                    controller: _password,
                    obscureText: true,
                    textInputAction: TextInputAction.done,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(labelText: 'الباسورد', hintText: '6 حروف على الأقل'),
                    onFieldSubmitted: (_) => _busy ? null : _submit(),
                    validator: (v) {
                      if ((v ?? '').isEmpty) return 'اكتب الباسورد';
                      if ((v ?? '').length < 6) return 'الباسورد قصير';
                      return null;
                    },
                  ),

                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _error!,
                      style: Tokens.label.copyWith(
                        color: Tokens.accentCrimson,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_info != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      _info!,
                      style: Tokens.label.copyWith(
                        color: Tokens.accentCyan,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],

                  const SizedBox(height: 22),
                  ElevatedButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? const SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Tokens.canvas,
                            ),
                          )
                        : Text(_isSignUp ? 'إنشاء حساب' : 'دخول'),
                  ),
                  const SizedBox(height: 4),
                  // الشيت جاهز، بس القالب الافتراضي للإيميل بيبعت لينك
                  // مش كود والتطبيق مفيهوش deep link — فبنقول الحقيقة
                  // بدل ما ندوس ومسار يفشل في نصه.
                  if (!_isSignUp)
                    passwordResetWithCode
                        ? TextButton(
                            onPressed: _busy
                                ? null
                                : () => showModalBottomSheet<void>(
                                      context: context,
                                      isScrollControlled: true,
                                      builder: (_) => ForgotPasswordSheet(
                                        auth: widget.auth,
                                        initialEmail: _email.text,
                                      ),
                                    ),
                            child: const Text('نسيت كلمة السر؟'),
                          )
                        : const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              'لو نسيت كلمة السر، كلّمنا وهنعملك واحدة جديدة.',
                              textAlign: TextAlign.center,
                              style: Tokens.caption,
                            ),
                          ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                              _isSignUp = !_isSignUp;
                              _error = null;
                              _info = null;
                            }),
                    child: Text(_isSignUp ? 'عندي حساب بالفعل — دخول' : 'معنديش حساب — أعمل واحد'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'الدخول بالإيميل بس. مفيش رسايل SMS ومش مطلوب رقم موبايل.',
                    textAlign: TextAlign.center,
                    style: Tokens.caption,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
