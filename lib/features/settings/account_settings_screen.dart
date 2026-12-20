import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../theme/app_theme.dart';
import '../profile/delete_account_screen.dart';
import 'settings_widgets.dart';

/// Edit the account name and bio. Profile photos have a separate feature.
class AccountSettingsScreen extends StatefulWidget {
  const AccountSettingsScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
    required this.initialName,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;
  final String initialName;

  static const int aboutMaxLength = 139;

  @override
  State<AccountSettingsScreen> createState() => _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends State<AccountSettingsScreen> {
  late String _name = widget.initialName;
  String? _about;
  bool _busy = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final card = await widget.repository.profileCard(widget.me.id);
      if (!mounted) return;
      setState(() {
        _about = card?.about;
        _name = card?.displayName ?? _name;
        _loaded = card != null;
      });
    } catch (_) {
      if (mounted) _toast('النبذة محمّلتش. جرّب تاني.');
    }
  }

  Future<void> _editName() async {
    final controller = TextEditingController(text: _name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('الاسم'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          decoration: const InputDecoration(labelText: 'الاسم الظاهر'),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (!mounted || result == null || result.isEmpty || result == _name) return;
    setState(() => _busy = true);
    try {
      await widget.repository.updateDisplayName(widget.me.id, result);
      if (!mounted) return;
      setState(() => _name = result);
      _toast('الاسم اتغير');
    } catch (error) {
      _toast(AuthService.arabicError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAbout() async {
    final controller = TextEditingController(text: _about ?? '');
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('النبذة'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: AccountSettingsScreen.aboutMaxLength,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: 'اكتب حاجة عنك',
            counterText: '',
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _busy = true);
    try {
      await widget.repository.setMyAbout(result);
      if (!mounted) return;
      setState(() => _about = result.isEmpty ? null : result);
      _toast('النبذة اتغيرت');
    } catch (error) {
      _toast(AuthService.arabicError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final about = _about;
    final danger = settingsDark(context)
        ? const Color(0xFFF15C6D)
        : const Color(0xFFC62828);
    return Scaffold(
      appBar: const SettingsAppBar('الحساب'),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.tokens.spacing.xxxl),
        children: <Widget>[
          SizedBox(height: context.tokens.spacing.xl),
          Center(
            child: Text(
              '@${widget.me.username}',
              textDirection: TextDirection.ltr,
              style: context.texts.bodySmall,
            ),
          ),
          SizedBox(height: context.tokens.spacing.xl),
          SettingsCard(
            children: <Widget>[
              SettingsTile(
                icon: Icons.badge_outlined,
                title: 'الاسم',
                subtitle: _name,
                onTap: _busy ? null : _editName,
              ),
              SettingsTile(
                icon: Icons.info_outline,
                title: 'النبذة',
                subtitle: (about == null || about.isEmpty)
                    ? 'اكتب حاجة عنك (${AccountSettingsScreen.aboutMaxLength} حرف كحد أقصى)'
                    : about,
                onTap: _busy ? null : (_loaded ? _editAbout : _load),
              ),
            ],
          ),
          SizedBox(height: context.tokens.spacing.lg),
          Padding(
            padding:
                EdgeInsets.symmetric(horizontal: context.tokens.spacing.xl),
            child: Text(
              'تقدر تحدد مين يشوف نبذتك من شاشة الخصوصية.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ),
          SizedBox(height: context.tokens.spacing.xl),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: OutlinedButton.icon(
              icon: const Icon(Icons.delete_outline, size: 20),
              label: const Text('حذف حسابي'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: danger,
                side: BorderSide(color: danger),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: _busy
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => DeleteAccountScreen(auth: widget.auth),
                      )),
            ),
          ),
        ],
      ),
    );
  }
}
