import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';
import '../settings/settings_widgets.dart';
import 'permission_prompt.dart';

/// قسم الأذونات في البروفايل: حالة كل إذن، وطريق مباشر لإعدادات النظام.
///
/// الحالة بتتقرأ من النظام كل مرة الشاشة تظهر، وكل مرة نرجع من الإعدادات —
/// عشان لو المستخدم فعّل الإذن من هناك يبان فورًا.
class PermissionsScreen extends StatefulWidget {
  const PermissionsScreen({super.key, this.service});

  final PermissionService? service;

  @override
  State<PermissionsScreen> createState() => _PermissionsScreenState();
}

class _PermissionsScreenState extends State<PermissionsScreen>
    with WidgetsBindingObserver {
  PermissionService get _service => widget.service ?? PermissionService.instance;

  static const List<AppPermission> _order = <AppPermission>[
    AppPermission.notifications,
    AppPermission.microphone,
    AppPermission.photos,
    AppPermission.camera,
  ];

  final Map<AppPermission, PermissionState?> _states =
      <AppPermission, PermissionState?>{};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  Future<void> _load() async {
    final states = <AppPermission, PermissionState?>{};
    for (final permission in _order) {
      states[permission] = await _service.refresh(permission);
    }
    if (!mounted) return;
    setState(() {
      _states
        ..clear()
        ..addAll(states);
      _loading = false;
    });
  }

  Future<void> _open(AppPermission permission) async {
    if (_states[permission] == PermissionState.granted) {
      await explainGrantedPermission(context, permission);
      return;
    }
    // نفس مسار الشرح والطلب بتاع باقي الشاشات: حوار قصير، طلب النظام،
    // ولو بقى مقفول نهائيًا بيطلع زرار «افتح الإعدادات».
    final outcome = await askForPermission(context, permission, service: _service);
    if (!mounted) return;
    if (outcome == PermissionOutcome.granted) await _load();
  }

  IconData _icon(AppPermission permission) {
    switch (permission) {
      case AppPermission.notifications:
        return Icons.notifications_active_outlined;
      case AppPermission.microphone:
        return Icons.mic_none_outlined;
      case AppPermission.photos:
        return Icons.photo_library_outlined;
      case AppPermission.camera:
        return Icons.photo_camera_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('الأذونات'),
      body: DesktopSettingsBody(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : SettingsScrollFade(
                child: ListView(
                  padding: EdgeInsets.only(bottom: context.spacing.xxl),
                  children: <Widget>[
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.spacing.lg,
                        context.spacing.lg,
                        context.spacing.lg,
                        context.spacing.sm,
                      ),
                      child: Text(
                        'كل إذن بنطلبه في لحظته: الإشعارات بعد أول دخول، '
                        'الميكروفون وقت التسجيل، والصور وقت الإرسال. '
                        'تقدر تقفل أي إذن من إعدادات النظام في أي وقت.',
                        style: context.texts.bodySmall,
                      ),
                    ),
                    const SettingsSectionLabel('الأذونات'),
                    SettingsCard(
                      children: <Widget>[
                        for (final permission in _order)
                          _permissionTile(permission),
                      ],
                    ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _permissionTile(AppPermission permission) {
    final state = _states[permission];
    final granted = state == PermissionState.granted;
    return ListTile(
      leading: Icon(
        _icon(permission),
        color: granted ? context.colors.success : context.colors.textDisabled,
      ),
      title: Text(permissionCopy[permission]!.title),
      subtitle: Text(permissionStateLabel(state), style: context.typography.meta),
      trailing: granted
          ? Icon(Icons.check_circle, color: context.colors.success, size: 20)
          : const Icon(Icons.chevron_right, size: 20, textDirection: TextDirection.rtl),
      // كل صف بيعمل حاجة: المفتوح بيشرح إزاي يتقفل، والمقفول بيطلبه أو
      // بيشرح خطوات فتحه من إعدادات النظام/المتصفح.
      onTap: () => _open(permission),
    );
  }
}
