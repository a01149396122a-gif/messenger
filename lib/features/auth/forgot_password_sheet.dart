import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/auth_service.dart';
import '../../theme/app_theme.dart';

/// استرجاع كلمة السر بكود على الإيميل — خطوتين في نفس الشيت.
///
/// من غيرها: أي حد نسي الباسورد كان مقفول بره التطبيق للأبد.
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

  @override
  void initState() {
    super.initState();
    final email = widget.initialEmail?.trim();
    if (email != null && email.isNotEmpty) _email.text = email;
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'اكتب الإيميل اللي سجلت بيه');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.sendPasswordResetCode(email);
      if (!mounted) return;
      setState(() => _codeSent = true);
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final code = _code.text.trim();
    final password = _password.text;
    if (code.length < 6) {
      setState(() => _error = 'الكود ٦ أرقام');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'الباسورد الجديد ٦ حروف على الأقل');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.auth.verifyPasswordResetCode(
        email: _email.text.trim(),
        code: code,
      );
      await widget.auth.updatePassword(password);
      if (!mounted) return;
      setState(() => _done = true);
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.spacing.xl,
          context.spacing.lg,
          context.spacing.xl,
          MediaQuery.of(context).viewInsets.bottom + context.spacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('نسيت كلمة السر', style: context.texts.titleLarge),
            SizedBox(height: context.spacing.sm),
            if (_done) ...<Widget>[
              Text(
                'اتغيرت. ادخل بالباسورد الجديد.',
                style: context.texts.bodyLarge,
              ),
              SizedBox(height: context.spacing.lg),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('تمام'),
              ),
            ] else if (!_codeSent) ...<Widget>[
              Text(
                'هنبعت كود ٦ أرقام على إيميلك، وتكتبه هنا مع الباسورد الجديد.',
                style: context.texts.bodySmall,
              ),
              SizedBox(height: context.spacing.md),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الإيميل'),
              ),
              if (_error != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.danger),
                  ),
                ),
              ],
              SizedBox(height: context.spacing.lg),
              FilledButton(
                onPressed: _busy ? null : _sendCode,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('ابعت الكود'),
              ),
            ] else ...<Widget>[
              Text(
                'الكود اتبعت على ${_email.text.trim()}. لو مش لاقيه، بص في الـ Spam.',
                style: context.texts.bodySmall,
              ),
              SizedBox(height: context.spacing.md),
              TextField(
                controller: _code,
                keyboardType: TextInputType.number,
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(6),
                ],
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الكود'),
              ),
              SizedBox(height: context.spacing.md),
              TextField(
                controller: _password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الباسورد الجديد'),
              ),
              if (_error != null) ...<Widget>[
                SizedBox(height: context.spacing.sm),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.danger),
                  ),
                ),
              ],
              SizedBox(height: context.spacing.lg),
              FilledButton(
                onPressed: _busy ? null : _confirm,
                child: _busy
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('غيّر الباسورد'),
              ),
              TextButton(
                onPressed: _busy ? null : _sendCode,
                child: const Text('ماجاتليش — ابعت تاني'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
