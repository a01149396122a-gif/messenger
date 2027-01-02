import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';

/// دايلوج «تغيير كلمة السر».
///
/// قبل كده كان حقل واحد بس (`_SingleFieldDialog`): مفيش تأكيد، والدوس على
/// «حفظ» وهو فاضي بيقفل الدايلوج من غير أي رسالة — يعني المستخدم مش عارف
/// إذا اتغيّرت ولا لأ، ولو كتب حرف غلط مرة بيفقد حسابه. نفس التطبيق في
/// «رقم سري جديد» عنده حقلين + شرط طول + رسالة خطأ والدياوج ما بيقفلش،
/// فده نفس النمط.
///
/// القواعد: الحد الأدنى [minLength]، الحقلين لازم يتطابقوا، والحفظ
/// متعطّل طول ما فيه حقل فاضي.
class NewPasswordDialog extends StatefulWidget {
  const NewPasswordDialog({super.key, this.minLength = kMinPasswordLength});

  /// أقل طول مقبول. الرقم ده هو نفس اللي بيتفرض في `_changePassword`.
  final int minLength;

  @override
  State<NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<NewPasswordDialog> {
  final TextEditingController _password = TextEditingController();
  final TextEditingController _confirm = TextEditingController();
  String? _error;

  @override
  void initState() {
    super.initState();
    _password.addListener(_onEdited);
    _confirm.addListener(_onEdited);
  }

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  void _onEdited() {
    // الخطأ القديم بيتشال أول ما المستخدم يعدّل، مش بيفضل لازق.
    setState(() => _error = null);
  }

  bool get _canSave =>
      _password.text.isNotEmpty && _confirm.text.isNotEmpty;

  String? _validationError() {
    final String password = _password.text;
    if (password.isEmpty) return 'اكتب كلمة السر الجديدة';
    if (password.length < widget.minLength) {
      return 'كلمة السر لازم تكون ${widget.minLength} حروف على الأقل';
    }
    if (_confirm.text.isEmpty) return 'أكد كلمة السر الجديدة';
    if (_confirm.text != password) return 'كلمتين السر مش زي بعض';
    return null;
  }

  void _submit() {
    final String? error = _validationError();
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(_password.text);
  }

  @override
  Widget build(BuildContext context) {
    final String hint = 'لازم ${widget.minLength} حروف على الأقل';
    return AlertDialog(
      title: const Text('تغيير كلمة السر'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          TextField(
            key: const ValueKey<String>('new-password'),
            controller: _password,
            autofocus: true,
            obscureText: true,
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(
              labelText: 'كلمة السر الجديدة',
            ),
          ),
          const SizedBox(height: Space.u12),
          TextField(
            key: const ValueKey<String>('new-password-confirm'),
            controller: _confirm,
            obscureText: true,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              labelText: 'تأكيد كلمة السر',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: Space.u8),
          Text(
            _error ?? hint,
            key: const ValueKey<String>('new-password-message'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: _error != null
                  ? Theme.of(context).colorScheme.error
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          key: const ValueKey<String>('new-password-save'),
          onPressed: _canSave ? _submit : null,
          child: const Text('حفظ'),
        ),
      ],
    );
  }
}

/// يفتح الدايلوج ويرجّع كلمة السر الجديدة، أو `null` لو المستخدم لغى.
Future<String?> showNewPasswordDialog(
  BuildContext context, {
  int minLength = kMinPasswordLength,
}) {
  return showAppDialog<String>(
    context: context,
    builder: (_) => NewPasswordDialog(minLength: minLength),
  );
}
