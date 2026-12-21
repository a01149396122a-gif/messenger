import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/app_version.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/design/app_chevron.dart';
import '../common/user_avatar.dart';
import '../update/update_gate.dart';
import 'help_screen.dart';
import 'account_settings_screen.dart';
import 'app_lock_settings_screen.dart';
import 'appearance_screen.dart';
import 'chats_settings_screen.dart';
import 'data_storage_screen.dart';
import 'notifications_settings_screen.dart';
import 'privacy_settings_screen.dart';
import 'settings_widgets.dart';
import '../../design/app_icons.dart';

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
  String _version = AppVersion.buildTime;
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

  bool _checkingUpdate = false;

  /// فحص عند الطلب: بيقرا السيرفر، ولو فيه نسخة أحدث بيفتح شاشة التحديث.
  Future<void> _checkUpdate() async {
    setState(() => _checkingUpdate = true);
    try {
      final gate = UpdateGateScope.maybeOf(context);
      final result = await gate?.check(force: true);
      if (!mounted) return;
      final update = result?.update;
      if (update == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('أنت على آخر نسخة')),
        );
        return;
      }
      if (gate != null) {
        await gate.openSheet(update, blocking: result!.blocking);
      }
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
    }
  }

  Future<void> _loadVersion() async {
    final label = await AppVersion.label();
    if (mounted && label.isNotEmpty) setState(() => _version = label);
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
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          _buildHeader(context),
          const SettingsSectionLabel('التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: AppIcons.account,
                title: 'الحساب',
                subtitle: 'الاسم والنبذة',
                onTap: _openAccount),
            SettingsTile(
                compact: true,
                icon: AppIcons.privacy,
                title: 'الخصوصية',
                subtitle: 'الظهور وعلامات القراءة والمحظورون',
                onTap: () => _open(
                    PrivacySettingsScreen(repository: widget.repository))),
            SettingsTile(
                compact: true,
                icon: AppIcons.appLock,
                title: 'قفل التطبيق',
                subtitle: 'رقم سري أو بصمة قبل ما يفتح',
                onTap: () => _open(const AppLockSettingsScreen())),
            SettingsTile(
                compact: true,
                icon: AppIcons.notifications,
                title: 'الإشعارات',
                subtitle: 'النغمة والاهتزاز والمعاينة',
                onTap: () => _open(const NotificationsSettingsScreen())),
            SettingsTile(
                compact: true,
                icon: AppIcons.storage,
                title: 'البيانات والتخزين',
                subtitle: 'التحميل التلقائي واستهلاك الشبكة ومساحة التخزين',
                onTap: () =>
                    _open(DataStorageScreen(repository: widget.repository))),
            SettingsTile(
                compact: true,
                icon: AppIcons.appearance,
                title: 'المظهر',
                // الوصف بيتقرا من نفس الوضع اللي بيرسم الشاشة فعلًا (الثيم
                // اللي فوقنا)، مش من الإعداد المحفوظ. قبل كده كان ممكن
                // يقول «داكن» والشاشة فاتحة.
                subtitle: _themeSubtitle(context),
                onTap: () => _open(const AppearanceScreen())),
            SettingsTile(
                compact: true,
                icon: AppIcons.chats,
                title: 'المحادثات',
                subtitle: 'الخلفية وحجم الخط',
                onTap: () =>
                    _open(ChatsSettingsScreen(repository: widget.repository))),
            // الخروج آخر جروب الحساب، بلون الخطر ومن غير سهم: مش تنقّل
            // لشاشة تانية، ده إجراء بيلغي الجلسة.
            SettingsTile(
                compact: true,
                icon: AppIcons.logout,
                title: 'تسجيل الخروج',
                showChevron: false,
                titleColor: settingsDanger(context),
                iconColor: settingsDanger(context),
                onTap:
                    _signingOut || widget.onSignOut == null ? null : _signOut),
          ]),
          const SettingsSectionLabel('المساعدة ومعلومات التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: AppIcons.help,
                title: 'المساعدة',
                subtitle: 'أسئلة شائعة والأذونات',
                onTap: () => _open(const HelpScreen())),
            SettingsTile(
                compact: true,
                icon: AppIcons.language,
                title: 'اللغة',
                value: 'العربية',
                onTap: () => _open(const _LanguageScreen())),
            SettingsTile(
                compact: true,
                icon: AppIcons.update,
                title: 'تحديث التطبيق',
                // الرقم لاتيني والجملة عربية: من غير LTR هنا خوارزمية
                // الاتجاه بتقلب الأجزاء فيطلع «152+0.3.132».
                subtitle: 'النسخة الحالية \u202A$_version\u202C',
                value: _checkingUpdate ? 'بيفحص...' : null,
                onTap: _checkingUpdate ? null : _checkUpdate),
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
            AppChevron(color: context.accents.metaRead),
          ],
        ),
      ),
    );
  }

  /// «داكن»/«فاتح» للحالة الفعلية، ولو الاختيار «حسب النظام» بنقول
  /// الحالة اللي النظام حسمها.
  String _themeSubtitle(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final mode = ThemeModeService.instance.mode.value;
    if (mode == ThemeMode.system) {
      return 'حسب النظام — ${dark ? 'داكن' : 'فاتح'}';
    }
    return dark ? 'داكن' : 'فاتح';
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
                icon: AppIcons.check,
                title: 'العربية',
                subtitle: 'اللغة الوحيدة المتاحة حاليًا',
                showChevron: false)
          ]),
        ]),
      );
}

// أفاتار الهيدر بقى `UserAvatar` زي البروفايل: صورة الحساب لو موجودة،
// ونفس أيقونة الشخص لو مفيش — مفيش حرف ولا دايرة مختلفة بين الشاشتين.
