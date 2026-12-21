import 'package:flutter/material.dart';

import '../../config/features.dart';
import '../../config/oauth.dart';
import '../../data/auth_service.dart';
import '../../theme/app_theme.dart';
import 'forgot_password_sheet.dart';
import 'legal_document.dart';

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
  bool _showPassword = false;
  bool _acceptedTerms = false;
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

  /// رابط نصي جوه السطر من غير الحشو اللي بيباعد الكلمات.
  Widget _legalLink(
          BuildContext context, String label, LegalDocument document) =>
      InkWell(
        onTap: () =>
            showLegalDocumentSheet(context, document: document),
        child: Text(
          label,
          style: context.texts.bodySmall?.copyWith(
            color: context.colors.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  Future<void> _submit() async {
    // الموافقة الأول: من غيرها مفيش معنى لبقية التحقق.
    if (_isSignUp && !_acceptedTerms) {
      setState(() => _error = 'لازم توافق على الشروط وسياسة الخصوصية الأول.');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });

    try {
      if (_isSignUp) {
        // قبل التسجيل: نتأكد إن الاسم متاح، وإلا auth بيرجّع خطأ غامض.
        // `null` = الفحص نفسه فشل → بنكمّل، والسيرفر هو الحكم.
        final free = await widget.auth.usernameAvailable(_username.text);
        if (free == false) {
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
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CircleAvatar(
                    radius: 38,
                    backgroundColor: context.colors.primaryContainer,
                    child: Icon(
                      Icons.chat_bubble_rounded,
                      color: context.colors.primary,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'رسايل',
                    textAlign: TextAlign.center,
                    style: context.texts.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'شات بينك وبين أصحابك',
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall,
                  ),
                  const SizedBox(height: 24),
                  OutlinedButton.icon(
                    onPressed: _googleBusy || _busy ? null : _google,
                    icon: _googleBusy
                        ? SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.colors.primary,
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
                      foregroundColor: context.colors.primary,
                      side: BorderSide(color: context.tokens.borderStrong),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(context.tokens.radii.md),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(child: Divider(color: context.tokens.border)),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: context.tokens.spacing.md),
                        child: Text('أو بالإيميل', style: context.texts.bodySmall),
                      ),
                      Expanded(child: Divider(color: context.tokens.border)),
                    ],
                  ),
                  const SizedBox(height: 20),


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
                    obscureText: !_showPassword,
                    textInputAction: TextInputAction.done,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'الباسورد',
                      hintText: '6 حروف على الأقل',
                      suffixIcon: IconButton(
                        tooltip: _showPassword
                            ? 'إخفاء الباسورد'
                            : 'إظهار الباسورد',
                        icon: Icon(_showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                        onPressed: () =>
                            setState(() => _showPassword = !_showPassword),
                      ),
                    ),
                    onFieldSubmitted: (_) => _busy ? null : _submit(),
                    validator: (v) {
                      if ((v ?? '').isEmpty) return 'اكتب الباسورد';
                      if ((v ?? '').length < 6) return 'الباسورد قصير';
                      return null;
                    },
                  ),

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
                        labelText: 'اسم المستخدم',
                        hintText: 'abdullah_99',
                        prefixText: '@',
                      ),
                      validator: (v) {
                        final value = (v ?? '').trim().toLowerCase();
                        if (value.isEmpty) return 'اختار يوزر';
                        if (value.length < 3 || value.length > 20) return 'اسم المستخدم من 3 لـ 20 حرف';
                        if (!RegExp(r'^[a-z0-9_]+$').hasMatch(value)) {
                          return 'حروف إنجليزي صغيرة وأرقام و _ بس';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_isSignUp) ...[
                    const SizedBox(height: 4),
                    Row(
                      // المربع على اليمين والنص بيتفرّع منه للشمال، زي أي صف عربي.
                      textDirection: TextDirection.rtl,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Checkbox(
                          value: _acceptedTerms,
                          onChanged: (value) => setState(
                              () => _acceptedTerms = value ?? false),
                        ),
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: <Widget>[
                              Text('أوافق على ',
                                  style: context.texts.bodySmall),
                              _legalLink(context, 'الشروط', draftTerms),
                              Text(' و', style: context.texts.bodySmall),
                              _legalLink(
                                  context, 'وسياسة الخصوصية', draftPrivacy),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],

                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _error!,
                      style: context.texts.labelMedium?.copyWith(
                        color: context.colors.error,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  if (_info != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _info!,
                      style: context.texts.labelMedium?.copyWith(
                        color: context.colors.primary,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],

                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    child: _busy
                        ? SizedBox(
                            height: 22,
                            width: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: context.colors.onPrimary,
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
                        : Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              'لو نسيت كلمة السر، كلّمنا وهنعملك واحدة جديدة.',
                              textAlign: TextAlign.center,
                              style: context.texts.bodySmall,
                            ),
                          ),
                  const SizedBox(height: 8),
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
                  Text(
                    'الدخول بالإيميل بس، مفيش رسائل نصية، ومش مطلوب رقم موبايل.',
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall,
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      ),
    );
  }
}
