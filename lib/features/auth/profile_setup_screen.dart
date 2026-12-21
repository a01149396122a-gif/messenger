import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../settings/settings_widgets.dart';
import '../../theme/design_tokens.dart';

/// أول مرة يدخل بعد التسجيل: يختار username فريد.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({
    super.key,
    required this.repository,
    required this.authUser,
    required this.onCreated,
  });

  final ChatRepository repository;
  final User authUser;
  final VoidCallback onCreated;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _displayName = TextEditingController();
  final _invite = TextEditingController();

  bool _busy = false;
  String? _error;

  static final RegExp _usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');

  @override
  void initState() {
    super.initState();
    final meta = widget.authUser.userMetadata;
    final suggested = meta?['display_name'];
    if (suggested is String && suggested.trim().isNotEmpty) {
      _displayName.text = suggested.trim();
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _displayName.dispose();
    _invite.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      // البوابة الأول: من غير دعوة، claim_username هيرفض.
      final code = _invite.text.trim().toUpperCase();
      if (code.isNotEmpty && !await widget.repository.redeemInvite(code)) {
        if (mounted) {
          setState(() => _error = 'الكود ما اتفعّلش. اتأكد منه وجرّب تاني.');
        }
        return;
      }
      if (!mounted) return;
      final name = _username.text.trim().toLowerCase();
      final free = await widget.repository.isUsernameFree(name);
      if (!free) {
        if (mounted) setState(() => _error = 'الاسم ده محجوز، جرّب غيره.');
        return;
      }
      await widget.repository.claimUsername(
        username: name,
        displayName: _displayName.text.trim(),
      );
      if (mounted) widget.onCreated();
    } catch (e) {
      if (mounted) setState(() => _error = AuthService.arabicError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // أول تشغيل: نفس لغة باقي الشاشات — عمود بحجم مقروء في النص،
    // ومسافات من التوكنز بدل أرقام مثبتة.
    return Scaffold(
      appBar: const SettingsAppBar('بروفايلك', back: false),
      body: SafeArea(
        child: DesktopSettingsBody(
        child: SettingsScrollFade(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(context.spacing.xl),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'اختار اسم مستخدم، أصحابك هيلاقوك بيه.',
                  style: context.texts.bodyLarge,
                ),
                const SizedBox(height: Space.u24),
                TextFormField(
                  controller: _username,
                  textDirection: TextDirection.ltr,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
                    LengthLimitingTextInputFormatter(20),
                  ],
                  decoration: InputDecoration(
                    labelText: 'اسم المستخدم',
                    hintText: settingsHintText(context, 'abdullah_k'),
                    prefixText: '@',
                    helperText: 'حروف إنجليزي صغيرة وأرقام و _ (٣ لـ ٢٠ حرف)',
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim().toLowerCase();
                    if (value.isEmpty) return 'اكتب اسم المستخدم';
                    if (!_usernamePattern.hasMatch(value)) {
                      return '٣ لـ ٢٠ حرف: a-z و 0-9 و _ بس'; // numerals-lint: ok (0-9 دي حروف مسموحة في اسم المستخدم، مش رقم بيتعرض)
                    }
                    return null;
                  },
                ),
                const SizedBox(height: Space.u14),
                TextFormField(
                  controller: _invite,
                  textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9]')),
                    LengthLimitingTextInputFormatter(8),
                  ],
                  decoration: InputDecoration(
                    labelText: 'كود الدعوة',
                    hintText: settingsHintText(context, 'ABCD2345'),
                    helperText: 'هتحتاج كود عشان تبدأ محادثات لو حسابك لسه مش متفعّل.',
                  ),
                ),
                const SizedBox(height: Space.u14),
                TextFormField(
                  controller: _displayName,
                  decoration: InputDecoration(
                    labelText: 'الاسم الظاهر',
                    hintText: settingsHintText(context, 'عبدالله خالد'),
                  ),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return 'اكتب اسمك';
                    if ((v ?? '').trim().length > 40) return 'الاسم طويل أوي';
                    return null;
                  },
                ),
                if (_error != null) ...[
                  const SizedBox(height: Space.u14),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      style: context.texts.labelMedium?.copyWith(
                        color: context.colors.danger,
                        height: 1.5,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
                const SizedBox(height: Space.u24),
                FilledButton(
                  onPressed: _busy ? null : _save,
                  child: _busy
                      ? SizedBox(
                          height: 22,
                          width: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.colors.surface,
                          ),
                        )
                      : const Text('يلا نبدأ'),
                ),
                const SizedBox(height: Space.u12),
                TextButton(
                  onPressed: _busy ? null : _signOut,
                  child: const Text('تسجيل خروج'),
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

  Future<void> _signOut() async {
    try {
      await AuthService().signOut();
    } catch (_) {
      // لو فشل، المستخدم يقفل التطبيق ويفتحه
    }
  }
}
