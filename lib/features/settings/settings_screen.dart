import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_version.dart';
import '../../data/auth_service.dart';import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../design/app_design.dart';
import '../../theme/app_theme.dart';
import '../common/user_avatar.dart';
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
  });

  final ChatRepository repository;
  final AuthService auth;
  final AppUser me;
  final Future<void> Function()? onSignOut;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late String _displayName = widget.me.displayName;
  late String _username = widget.me.username;
  String? _about;
  String? _version;
  bool _signingOut = false;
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

  Future<void> _loadVersion() async {
    final label = await AppVersion.label();
    if (mounted && label != null) setState(() => _version = label);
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

  /// بينسخ رقم الدعم من بند «تواصل مع المطور».
  Future<void> _copyDeveloperPhone() async {
    await Clipboard.setData(const ClipboardData(text: developerPhone));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('اتنسخ رقم الدعم')),
    );
  }

  Future<void> _open(Widget screen) async {    await Navigator.of(context).push(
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
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          _buildHeader(context),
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
            // البند الوحيد اللي فيه بصمة المطوّر ورقم الدعم — في مكان
            // واحد بس في التطبيق كله، والاتنين جوه Directionality.ltr
            // عشان الأرقام والرموز تترتب صح وسط واجهة عربية.
            SettingsTile(
                compact: true,
                icon: Icons.support_agent,
                title: 'تواصل مع المطور',
                showChevron: false,
                trailing: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Text(
                        developerSignature,
                        maxLines: 1,
                        style: context.typography.meta
                            .copyWith(color: context.colors.textPrimary),
                      ),
                      SizedBox(height: context.spacing.xs),
                      Text(
                        developerPhone,
                        maxLines: 1,
                        style: context.typography.meta
                            .copyWith(color: context.colors.textSecondary),
                      ),
                    ],
                  ),
                ),
                onTap: _copyDeveloperPhone),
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
          context.spacing.lg,
          context.spacing.md,
          context.spacing.lg,
          context.spacing.sm,
        ),
        child: Row(
          children: <Widget>[
            UserAvatar(
              uid: widget.me.id,
              name: _displayName,
              path: widget.me.avatarUrl,
              radius: 34,
            ),
            SizedBox(width: context.spacing.lg),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    _displayName,
                    style: context.texts.titleLarge,
                    // على التابلت الاسم الطويل بيلف سطرين بدل ما يتقص.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  SizedBox(height: context.spacing.xs),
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
            Icon(Icons.chevron_right, size: 20, color: context.colors.textDisabled),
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

// أفاتار الهيدر بقى `UserAvatar` زي البروفايل: صورة الحساب لو موجودة،
// ونفس أيقونة الشخص لو مفيش — مفيش حرف ولا دايرة مختلفة بين الشاشتين.
