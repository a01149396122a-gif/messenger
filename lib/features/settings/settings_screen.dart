import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_version.dart';
import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/models/app_user.dart';
import '../../data/theme_mode_service.dart';
import '../../theme/app_theme.dart';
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

  bool _checkingUpdate = false;

  /// فحص عند الطلب: بيقرا السيرفر، ولو فيه نسخة أحدث بيفتح شاشة التحديث.
  ///
  /// لو الفحص نفسه فشل (نت أو سيرفر) لازم تظهر رسالة: قبل كده كان
  /// السبينر بيقف وبس، والمستخدم مش عارف إذا كان في تحديث ولا لأ.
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
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content:
                Text('مش قادر أفحص التحديث دلوقتي — اتأكد من النت وجرّب تاني.')),
      );
    } finally {
      if (mounted) setState(() => _checkingUpdate = false);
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

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(
      AppPageRoute<void>(builder: (_) => screen),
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
          // المواصفة: ٤ مجموعات بينهم u20، وكل مجموعة sectionHeader + كارت.
          const SettingsSectionLabel('الحساب والخصوصية'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.person_outline_rounded,
                title: 'الحساب',
                subtitle: 'الاسم والنبذة',
                onTap: _openAccount),
            SettingsTile(
                compact: true,
                icon: Icons.lock_outline_rounded,
                title: 'الخصوصية',
                subtitle: 'الظهور وعلامات القراءة والمحظورون',
                onTap: () => _open(
                    PrivacySettingsScreen(repository: widget.repository))),
            SettingsTile(
                compact: true,
                icon: Icons.fingerprint,
                title: 'قفل التطبيق',
                subtitle: 'رقم سري أو بصمة قبل ما يفتح',
                onTap: () => _open(const AppLockSettingsScreen())),
          ]),
          const SettingsSectionLabel('الإشعارات والبيانات'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.notifications_none_rounded,
                title: 'الإشعارات',
                subtitle: 'النغمة والاهتزاز والمعاينة',
                onTap: () => _open(const NotificationsSettingsScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.data_usage_rounded,
                title: 'البيانات والتخزين',
                subtitle: 'التحميل التلقائي واستهلاك الشبكة والكاش',
                onTap: () =>
                    _open(DataStorageScreen(repository: widget.repository))),
          ]),
          const SettingsSectionLabel('الشكل والمحادثات'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.palette_outlined,
                title: 'المظهر',
                subtitle: ThemeModeService.label(
                    ThemeModeService.instance.mode.value),
                onTap: () => _open(const AppearanceScreen())),
            SettingsTile(
                compact: true,
                icon: Icons.chat_outlined,
                title: 'المحادثات',
                subtitle: 'الخلفية وحجم الخط',
                onTap: () =>
                    _open(ChatsSettingsScreen(repository: widget.repository))),
          ]),
          const SettingsSectionLabel('المساعدة ومعلومات التطبيق'),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.help_outline_rounded,
                title: 'المساعدة',
                subtitle: 'أسئلة شائعة والأذونات',
                onTap: () => _open(const HelpScreen())),
            // اللغة: «العربية» بس، بدون سهم زي المواصفة.
            //
            // قبل كده الصف كان بيفتح شاشة كاملة جواها بند واحد ومفيش
            // منها أي اختيار: المستخدم بيروح ويرجع على الفاضي. دلوقتي
            // بيقول الحقيقة في سطر مكانه.
            SettingsTile(
                compact: true,
                icon: Icons.language_rounded,
                title: 'اللغة',
                subtitle: 'العربية فقط',
                value: 'العربية',
                showChevron: false,
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('التطبيق عربي بس دلوقتي — مفيش لغات تانية.')),
                    )),
            SettingsTile(
                compact: true,
                icon: Icons.system_update_alt_rounded,
                title: 'تحديث التطبيق',
                subtitle: 'النسخة الحالية ${_version ?? 'غير معروفة'}',
                value: _checkingUpdate ? 'بيفحص...' : null,
                onTap: _checkingUpdate ? null : _checkUpdate),
          ]),
          // تذييل: الإصدار في النص، وزر الخروج في كارت لوحده بلون danger.
          Padding(
            padding: EdgeInsetsDirectional.only(
              top: Space.u20,
              bottom: Space.u12,
            ),
            child: Center(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  _version == null ? '' : 'رسايل $_version',
                  style: context.typography.meta
                      .copyWith(color: context.colors.textSecondary),
                ),
              ),
            ),
          ),
          SettingsCard(children: [
            SettingsTile(
                compact: true,
                icon: Icons.logout_rounded,
                iconColor: context.colors.danger,
                titleColor: context.colors.danger,
                title: 'تسجيل الخروج',
                showChevron: false,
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
            Icon(Icons.chevron_right, size: 20, color: context.colors.textDisabled,
                textDirection: TextDirection.rtl),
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

// أفاتار الهيدر بقى `UserAvatar` زي البروفايل: صورة الحساب لو موجودة،
// ونفس أيقونة الشخص لو مفيش — مفيش حرف ولا دايرة مختلفة بين الشاشتين.
