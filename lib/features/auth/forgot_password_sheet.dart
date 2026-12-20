import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/auth_service.dart';
import '../../theme/design_tokens.dart';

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
      setState(() => _error = 'الكود 6 أرقام');
      return;
    }
    if (password.length < 6) {
      setState(() => _error = 'الباسورد الجديد 6 حروف على الأقل');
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
          Tokens.s20,
          Tokens.s16,
          Tokens.s20,
          MediaQuery.of(context).viewInsets.bottom + Tokens.s20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('نسيت كلمة السر', style: Tokens.screenTitle),
            const SizedBox(height: Tokens.s8),
            if (_done) ...<Widget>[
              const Text(
                'اتغيرت. ادخل بالباسورد الجديد.',
                style: Tokens.body,
              ),
              const SizedBox(height: Tokens.s16),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('تمام'),
              ),
            ] else if (!_codeSent) ...<Widget>[
              const Text(
                'هنبعت كود 6 أرقام على إيميلك، وتكتبه هنا مع الباسورد الجديد.',
                style: Tokens.caption,
              ),
              const SizedBox(height: Tokens.s12),
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الإيميل'),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: Tokens.s8),
                Text(_error!, style: Tokens.caption.copyWith(color: Tokens.accentCrimson)),
              ],
              const SizedBox(height: Tokens.s16),
              ElevatedButton(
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
                style: Tokens.caption,
              ),
              const SizedBox(height: Tokens.s12),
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
              const SizedBox(height: Tokens.s10),
              TextField(
                controller: _password,
                obscureText: true,
                textDirection: TextDirection.ltr,
                decoration: const InputDecoration(labelText: 'الباسورد الجديد'),
              ),
              if (_error != null) ...<Widget>[
                const SizedBox(height: Tokens.s8),
                Text(_error!, style: Tokens.caption.copyWith(color: Tokens.accentCrimson)),
              ],
              const SizedBox(height: Tokens.s16),
              ElevatedButton(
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
