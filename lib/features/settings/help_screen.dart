import 'dart:async';

import 'package:flutter/material.dart';
import '../../design/app_motion.dart';

import '../../data/app_version.dart';
import '../../data/permission_service.dart';
import '../../theme/app_theme.dart';
import '../permissions/permissions_screen.dart';
import 'settings_widgets.dart';

/// المساعدة: أسئلة شائعة قصيرة، إصدار التطبيق، وحالة الأذونات الحقيقية.
///
/// «مش متاح على الجهاز ده» بتظهر بس لما المنصة نفسها متردّش على حالة
/// الإذن (status == null)، مش لمجرد إن الإذن مقفول.
class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key, this.service});

  final PermissionService? service;

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  PermissionService get _service =>
      widget.service ?? PermissionService.instance;

  static const List<AppPermission> _order = <AppPermission>[
    AppPermission.microphone,
    AppPermission.photos,
    AppPermission.notifications,
  ];

  static const List<(String, String)> _faq = <(String, String)>[
    (
      'مش لاقي رسالة وصلتني',
      'افتح المحادثة واسحب لتحت عشان يحدّث. لو لسه مش ظاهرة، اتأكد من النت '
          'وإن التطبيق مش مقفول من إعدادات البطارية.'
    ),
    (
      'الصور والرسايل الصوتية مش بتفتح',
      'لو «التحميل التلقائي» مقفول على نوع الشبكة اللي انت عليها، الميديا '
          'بتتنزّل لما تضغط عليها. تقدر تغيّرها من البيانات والتخزين.'
    ),
    (
      'مش بسمع نغمة الرسايل',
      'الإشعارات محتاجة إذن من النظام. لو الإذن مرفوض نهائيًا، التطبيق مش '
          'هيقدر يطلبه تاني — لازم تفعّله من إعدادات الجهاز.'
    ),
    (
      'غيّرت اسم المستخدم ومش عارف أغيّره تاني',
      'اسم المستخدم بيتغيّر مرة كل أسبوعين (١٤ يوم)، والتاريخ اللي تقدر تغيّره فيه '
          'بيظهر في الرسالة نفسها.'
    ),
  ];

  String? _version;
  final Map<AppPermission, PermissionState?> _states =
      <AppPermission, PermissionState?>{};
  bool _loading = true;

  /// مؤقت واحد لمهلة قراءة الأذونات، بنقفله مع الشاشة.
  ///
  /// قبل كده كانت المهلة `.timeout(5s)` على كل إذن لوحده. الـ`.timeout`
  /// بيعمل مؤقت جوه نفسه ومفيش طريقة نقفله، فلو المستخدم قفل الشاشة قبل
  /// ما الخمس ثواني تخلص، الأربع مؤقتات بيفضلوا شغالين بعد ما الشاشة
  /// اتمسحت (تسريب حقيقي، مش عيب تست بس).
  Timer? _permissionTimeout;

  @override
  void initState() {
    super.initState();
    unawaited(_loadVersion());
    unawaited(_loadPermissions());
  }

  @override
  void dispose() {
    _permissionTimeout?.cancel();
    _permissionTimeout = null;
    super.dispose();
  }

  Future<void> _loadVersion() async {
    final label = await AppVersion.label();
    if (mounted && label != null) setState(() => _version = label);
  }

  Future<void> _loadPermissions() async {
    final states = <AppPermission, PermissionState?>{};
    // القناة ممكن ما تردش (منصة مش مدعومة) — بنقفل الحالة بدل سبينر أبدي.
    // مؤقت واحد للشاشة كلها، وبيتقفل في dispose.
    _permissionTimeout ??= Timer(
        const Duration(seconds: 5), // design-lint: ok (مهلة، مش حركة)
        () {
      if (mounted && _loading) setState(() => _loading = false);
    });
    for (final permission in _order) {
      states[permission] = await _service.status(permission);
    }
    _permissionTimeout?.cancel();
    _permissionTimeout = null;
    if (!mounted) return;
    setState(() {
      _states
        ..clear()
        ..addAll(states);
      _loading = false;
    });
  }

  static String _permissionTitle(AppPermission permission) =>
      switch (permission) {
        AppPermission.microphone => 'الميكروفون',
        AppPermission.photos => 'الصور',
        AppPermission.notifications => 'الإشعارات',
        AppPermission.camera => 'الكاميرا',
      };

  static String _permissionState(PermissionState? state) => switch (state) {
        PermissionState.granted => 'مفعّل',
        PermissionState.denied => 'مقفول',
        PermissionState.permanentlyDenied => 'مرفوض نهائيًا',
        // «مش متاح على الجهاز ده» كانت بتطلع على الويب للتلات أذونات مع إن
        // الإذن بيتطلب وقت الاستخدام فعلًا — نص محايد بدلها.
        null => 'محتاج إذن',
      };

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('المساعدة', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                const SettingsSectionLabel('أسئلة شائعة'),
                SettingsCard(
                  children: <Widget>[
                    for (final (question, answer) in _faq)
                      ExpansionTile(
                        leading: Icon(Icons.help_outline,
                            size: 22, color: context.colors.textSecondary),
                        title: Text(question, style: context.texts.bodyLarge),
                        childrenPadding: EdgeInsetsDirectional.only(
                          start: context.spacing.lg,
                          end: context.spacing.lg,
                          bottom: context.spacing.md,
                        ),
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(answer, style: context.texts.bodySmall),
                        ],
                      ),
                  ],
                ),
                const SettingsSectionLabel('الأذونات'),
                SettingsCard(
                  children: <Widget>[
                    for (final permission in _order)
                      SettingsTile(
                        icon: switch (permission) {
                          AppPermission.microphone => Icons.mic_none,
                          AppPermission.photos => Icons.photo_outlined,
                          AppPermission.notifications =>
                            Icons.notifications_none,
                          AppPermission.camera => Icons.photo_camera_outlined,
                        },
                        title: _permissionTitle(permission),
                        subtitle: _loading
                            ? 'بنتأكد…'
                            : _permissionState(_states[permission]),
                        showChevron: false,
                      ),
                    SettingsTile(
                      icon: Icons.settings_outlined,
                      title: 'إعدادات الأذونات',
                      subtitle: 'تفتح شاشة الأذونات وإعدادات الجهاز',
                      onTap: () => Navigator.of(context).push(
                        AppPageRoute<void>(
                            builder: (_) => const PermissionsScreen()),
                      ),
                    ),
                  ],
                ),
                const SettingsSectionLabel('معلومات التطبيق'),
                SettingsCard(
                  children: <Widget>[
                    SettingsTile(
                      icon: Icons.info_outline,
                      title: 'إصدار التطبيق',
                      value: _version ?? 'غير متاح',
                      showChevron: false,
                    ),
                    const SettingsTile(
                      icon: Icons.chat_bubble_outline,
                      title: 'رسايل',
                      subtitle: 'محادثة بينك وبين أصحابك',
                      showChevron: false,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
