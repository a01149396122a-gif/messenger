import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../data/permission_service.dart';
import '../../theme/app_theme.dart';
import 'help_screen.dart';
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
    this.onSignOut,
    this.permissionService,
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;
  final Future<void> Function()? onSignOut;

  /// للاختبار: خدمة أذونات بديلة بدل نسخة التطبيق.
  final PermissionService? permissionService;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _displayName = widget.me.displayName;
  late String _username = widget.me.username;
  String? _about;
  String? _version;
  bool _signingOut = false;
  PermissionState? _notifications;
  bool _openingSettings = false;
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_loadVersion());
    unawaited(_loadNotificationPermission());
  }

  Future<void> _load() async {
    try {
      final card = await widget.repository.profileCard(widget.me.id);
      if (card == null || !mounted) return;
      setState(() {
        _displayName = card.displayName;
        _username = card.username;
        _about = card.about;
      });
    } catch (_) {
      // Keep the last known profile if network is unavailable.
    }
  }

  /// لو الإذن مقفول، الشاشة بتقول للمستخدم يفعّله منين.
  Future<void> _loadNotificationPermission() async {
    final state =
        await (widget.permissionService ?? PermissionService.instance)
            .status(AppPermission.notifications);
    if (mounted) setState(() => _notifications = state);
  }

  Future<void> _openNotificationSettings() async {
    if (_openingSettings) return;
    setState(() => _openingSettings = true);
    try {
      await (widget.permissionService ?? PermissionService.instance)
          .openSettings(notifications: true);
    } catch (_) {
      // المنصة مش مدعومة: مفيش حاجة نعملها.
    } finally {
      if (mounted) {
        setState(() => _openingSettings = false);
        unawaited(_loadNotificationPermission());
      }
    }
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted && info.version.isNotEmpty)
        setState(() => _version = info.version);
    } catch (_) {
      // Do not display a guessed version when platform metadata is absent.
    }
  }

  Future<void> _signOut() async {
    final signOut = widget.onSignOut;
    if (signOut == null || _signingOut) return;
    setState(() => _signingOut = true);
    try {
      await signOut();
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('الخروج مكملش. جرّب تاني.')),
        );
    } finally {
      if (mounted) setState(() => _signingOut = false);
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
      appBar: const SettingsAppBar('الإعدادات'),
      body: DesktopSettingsBody(child: SettingsScrollFade(child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: ListView(
        controller: _scroll,
        padding: EdgeInsets.only(bottom: context.tokens.spacing.xxxl),
        children: <Widget>[
          _buildHeader(context),
          if (_notifications == PermissionState.denied ||
              _notifications == PermissionState.permanentlyDenied)
            _NotificationWarning(
              onOpenSettings: _openingSettings ? null : _openNotificationSettings,
            ),
          const SettingsSectionLabel('التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.person_outline,
                title: 'الحساب',
                subtitle: 'الاسم والنبذة',
                onTap: _openAccount),
            SettingsTile(
                compact: true,
                icon: Icons.lock_outline,
                title: 'الخصوصية',
                subtitle: 'الظهور وعلامات القراءة والمحظورون',
                onTap: () => _open(
                    PrivacySettingsScreen(repository: widget.repository))),
            SettingsTile(
                compact: true,
                icon: Icons.notifications_none,
                title: 'الإشعارات',
                subtitle: 'النغمة والاهتزاز والمعاينة',
                onTap: () => _open(const NotificationsSettingsScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.data_usage,
                title: 'البيانات والتخزين',
                subtitle: 'التحميل التلقائي واستهلاك الشبكة والكاش',
                onTap: () =>
                    _open(DataStorageScreen(repository: widget.repository))),
            SettingsTile(
                compact: true,
                icon: Icons.brightness_6_outlined,
                title: 'المظهر',
                subtitle: ThemeModeService.label(
                    ThemeModeService.instance.mode.value),
                onTap: () => _open(const AppearanceScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.chat_bubble_outline,
                title: 'المحادثات',
                subtitle: 'الخلفية وحجم الخط',
                onTap: () =>
                    _open(ChatsSettingsScreen(repository: widget.repository))),
          ]),
          const SettingsSectionLabel('الأمان'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.devices_outlined,
                title: 'الأجهزة المرتبطة',
                subtitle: 'الأجهزة اللي داخلة على حسابك',
                showChevron: false,
                trailing: const FeatureStatusBadge()),
            SettingsTile(
                compact: true,
                icon: Icons.verified_user_outlined,
                title: 'التحقق بخطوتين',
                subtitle: 'طبقة حماية زيادة على الدخول',
                showChevron: false,
                trailing: const FeatureStatusBadge()),
          ]),
          const SettingsSectionLabel('المساعدة ومعلومات التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.help_outline,
                title: 'المساعدة',
                subtitle: 'أسئلة شائعة والأذونات',
                onTap: () => _open(const HelpScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.language,
                title: 'اللغة',
                value: 'العربية',
                onTap: () => _open(const _LanguageScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.info_outline,
                title: 'إصدار التطبيق',
                value: _version ?? 'غير متاح',
                showChevron: false),
            SettingsTile(
                compact: true,
                icon: Icons.logout,
                title: 'تسجيل الخروج',
                onTap:
                    _signingOut || widget.onSignOut == null ? null : _signOut),
          ]),
        ],
      )))),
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
                    '@$_username',
                    textDirection: TextDirection.ltr,
                    style: context.texts.bodySmall,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (about != null && about.isNotEmpty)
                    Text(
                      about,
                      style: context.texts.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, size: 20, color: context.tokens.textMuted),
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

class _LanguageScreen extends StatelessWidget {
  const _LanguageScreen();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: const SettingsAppBar('اللغة'),
        body: ListView(children: const [
          SettingsSectionLabel('لغة التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                icon: Icons.check,
                title: 'العربية',
                subtitle: 'اللغة الوحيدة المتاحة حاليًا',
                showChevron: false)
          ]),
        ]),
      );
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

/// تنبيه الإشعارات: بيظهر بس لما الإذن مقفول فعلًا، وفيه طريق للإعدادات.
class _NotificationWarning extends StatelessWidget {
  const _NotificationWarning({required this.onOpenSettings});

  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.tokens.spacing.lg,
        context.tokens.spacing.lg,
        context.tokens.spacing.lg,
        0,
      ),
      child: Container(
        padding: EdgeInsets.all(context.tokens.spacing.md),
        decoration: BoxDecoration(
          color: context.tokens.surfaceElevated,
          borderRadius: BorderRadius.circular(context.tokens.radii.lg),
          border: Border.all(color: context.colors.error.withValues(alpha: .5)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(Icons.notifications_off_outlined,
                size: 22, color: context.colors.error),
            SizedBox(width: context.tokens.spacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('الإشعارات مقفولة', style: context.texts.titleSmall),
                  SizedBox(height: 2),
                  Text(
                    'مش هتوصلك نغمة ولا معاينة رسالة لحد ما تفعّلها من إعدادات الجهاز.',
                    style: context.texts.bodySmall,
                  ),
                  TextButton(
                    onPressed: onOpenSettings,
                    child: const Text('افتح إعدادات الإشعارات'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
