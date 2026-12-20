import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../theme/app_theme.dart';
import '../profile/delete_account_screen.dart';
import 'account_settings_screen.dart';
import 'appearance_screen.dart';
import 'chats_settings_screen.dart';
import 'data_storage_screen.dart';
import 'notifications_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'settings_widgets.dart';

/// شاشة الإعدادات الكاملة — نفس ترتيب واتساب:
/// الحساب، الخصوصية، الإشعارات، البيانات والتخزين، المظهر، المحادثات.
///
/// القاعدة اللي ماشية على الشاشة دي: أي حاجة بتخص خصوصيتك بين الناس
/// (آخر ظهور/الصورة/النبذة/الحالة/علامات القراءة) بتتحفظ في السيرفر
/// (`privacy_settings`)، والسيرفر هو اللي بيفرضها. اللي بيخص الجهاز
/// (نغمة/اهتزاز/حجم خط) بيتحفظ محليًا.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.repository,
    required this.auth,
    required this.me,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _displayName = widget.me.displayName;
  String? _about;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final card = await widget.repository.profileCard(widget.me.id);
      if (card == null || !mounted) return;
      setState(() {
        _displayName = card.displayName;
        _about = card.about;
      });
    } catch (_) {
      // Keep the last known profile if network is unavailable.
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات')),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.tokens.spacing.xxxl),
        children: <Widget>[
          _buildHeader(context),

          const SettingsSectionLabel('الإعدادات'),
          SettingsCard(children: [
            SettingsTile(
                icon: Icons.person_outline,
                title: 'الحساب',
                subtitle: 'الاسم والنبذة',
                onTap: _openAccount),
            SettingsTile(
                icon: Icons.lock_outline,
                title: 'الخصوصية',
                subtitle: 'الظهور وعلامات القراءة والمحظورون',
                onTap: () => _open(
                    PrivacySettingsScreen(repository: widget.repository))),
            SettingsTile(
                icon: Icons.notifications_none,
                title: 'الإشعارات',
                subtitle: 'النغمة والاهتزاز والمعاينة',
                onTap: () => _open(const NotificationsSettingsScreen())),
            SettingsTile(
                icon: Icons.data_usage,
                title: 'البيانات والتخزين',
                subtitle: 'التحميل التلقائي واستهلاك الشبكة والكاش',
                onTap: () =>
                    _open(DataStorageScreen(repository: widget.repository))),
            SettingsTile(
                icon: Icons.brightness_6_outlined,
                title: 'المظهر',
                subtitle: ThemeModeService.label(
                    ThemeModeService.instance.mode.value),
                onTap: () => _open(const AppearanceScreen())),
            SettingsTile(
                icon: Icons.chat_bubble_outline,
                title: 'المحادثات',
                subtitle: 'الخلفية وحجم الخط',
                onTap: () =>
                    _open(ChatsSettingsScreen(repository: widget.repository))),
          ]),

          const SizedBox(height: 8),
          // حذف الحساب — مقصود إنه بعيد عن باقي الإعدادات ومكتوب بالأحمر.
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.tokens.spacing.lg,
              vertical: context.tokens.spacing.sm,
            ),
            child: OutlinedButton.icon(
              onPressed: () => _open(DeleteAccountScreen(auth: widget.auth)),
              icon: const Icon(Icons.delete_outline, size: 20),
              label: const Text('حذف حسابي'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: context.colors.error,
                side: BorderSide(
                    color: context.colors.error.withValues(alpha: 0.6)),
                textStyle: context.texts.labelLarge,
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: context.tokens.spacing.lg,
              vertical: context.tokens.spacing.xs,
            ),
            child: Text(
              'هتشوف تفاصيل الحذف قبل ما تأكده.',
              textAlign: TextAlign.center,
              style: context.texts.bodySmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final about = _about;
    return InkWell(
      onTap: _openAccount,
      child: Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          context.tokens.spacing.lg,
          context.tokens.spacing.md,
          context.tokens.spacing.lg,
          context.tokens.spacing.sm,
        ),
        child: Row(
          children: <Widget>[
            _Avatar(
              name: _displayName,
              radius: 34,
            ),
            SizedBox(width: context.tokens.spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _displayName,
                    style: context.texts.titleLarge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: context.tokens.spacing.xs),
                  Text(
                    (about == null || about.isEmpty)
                        ? '@${widget.me.username}'
                        : about,
                    style: context.texts.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_left, size: 20, color: context.tokens.textMuted),
          ],
        ),
      ),
    );
  }

  void _openAccount() => _open(AccountSettingsScreen(
        repository: widget.repository,
        auth: widget.auth,
        me: widget.me,
        initialName: _displayName,
      ));
}

/// أفاتار: الصورة لو موجودة، وإلا أول حرف من الاسم.
class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.radius});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim().substring(0, 1);
    return CircleAvatar(
      radius: radius,
      backgroundColor: context.colors.primaryContainer,
      child: Text(letter,
          style: context.texts.headlineSmall?.copyWith(
            color: context.colors.onPrimaryContainer,
          )),
    );
  }
}
