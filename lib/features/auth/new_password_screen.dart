import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';

/// شاشة كلمة السر الجديدة — آخر خطوة في مسار استرجاع كلمة السر على الويب.
///
/// المستخدم بيوصل هنا بعد ما يدوس اللينك اللي في الإيميل: Supabase بيفتح
/// الموقع بجلسة مؤقتة (`type=recovery`) مسموح لها بتغيير الباسورد بس.
class NewPasswordScreen extends StatefulWidget {
  const NewPasswordScreen({super.key, required this.auth});

  final AuthService auth;

  @override
  State<NewPasswordScreen> createState() => _NewPasswordScreenState();
}

class _NewPasswordScreenState extends State<NewPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();

  bool _busy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.updatePassword(_password.text);
      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('كلمة السر اتغيرت — ادخل بيها دلوقتي')),
      );
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('كلمة سر جديدة'),
      // شاشة نموذج: نفس سقف عرض `Layout.maxWidthForm` زي شاشة الدخول،
      // فالحقول ما تتمددش على الويب أكتر من الطول المقروء.
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxWidthForm),
            child: SingleChildScrollView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u20,
                vertical: Space.u20,
              ),
              // كارت النموذج: r16 بحد border وظل card.
              child: Container(
                padding: const EdgeInsets.all(Space.u16),
                decoration: BoxDecoration(
                  color: context.colors.card,
                  borderRadius: BorderRadius.circular(Radii.r16),
                  border: Border.all(
                    color: context.colors.border,
                    width: Sizes.borderWidth,
                  ),
                  boxShadow: context.shadows.card,
                ),
                child: Form(
                key: _formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'اكتب كلمة السر الجديدة مرتين.',
                      style: context.texts.bodyMedium,
                    ),
                    const SizedBox(height: Space.u16),
                    TextFormField(
                      controller: _password,
                      obscureText: !_showPassword,
                      textDirection: TextDirection.ltr,
                      style: context.typography.body,
                      decoration: settingsFieldDecoration(
                        context,
                        labelText: 'كلمة السر الجديدة',
                        // زر العين 48×48 جوه الحقل.
                        suffixIcon: SizedBox(
                          width: Sizes.touchTargetMin,
                          height: Sizes.touchTargetMin,
                          child: IconButton(
                            tooltip: _showPassword
                                ? 'إخفاء كلمة السر'
                                : 'إظهار كلمة السر',
                            icon: Icon(
                              _showPassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: Sizes.iconMd,
                              color: context.colors.textSecondary,
                            ),
                            onPressed: _busy
                                ? null
                                : () => setState(
                                    () => _showPassword = !_showPassword),
                          ),
                        ),
                      ),
                      validator: (value) {
                        if ((value ?? '').length < kMinPasswordLength) {
                          return 'كلمة السر قصيرة، خليها '
                              '$kMinPasswordLength حروف على الأقل';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: Space.u12),
                    TextFormField(
                      controller: _confirm,
                      obscureText: !_showPassword,
                      textDirection: TextDirection.ltr,
                      style: context.typography.body,
                      decoration: settingsFieldDecoration(
                        context,
                        labelText: 'تأكيد كلمة السر',
                      ),
                      validator: (value) {
                        if ((value ?? '') != _password.text) {
                          return 'الكلمتين مش زي بعض';
                        }
                        return null;
                      },
                      onFieldSubmitted: (_) => _busy ? null : _save(),
                    ),
                    if (_error != null) ...<Widget>[
                      const SizedBox(height: Space.u12),
                      settingsErrorBar(context, _error!),
                    ],
                    const SizedBox(height: Space.u20),
                    settingsPrimaryButton(
                      context,
                      label: 'احفظ',
                      loading: _busy,
                      onPressed: _save,
                    ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
