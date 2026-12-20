import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';
import 'permission_prompt.dart';
import 'xiaomi_guide_screen.dart';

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
  ];

  final Map<AppPermission, PermissionState?> _states =
      <AppPermission, PermissionState?>{};
  bool _loading = true;
  bool _xiaomi = false;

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
    final vendor = await _service.deviceVendor();
    if (!mounted) return;
    setState(() {
      _states
        ..clear()
        ..addAll(states);
      _xiaomi = vendor.isXiaomi;
      _loading = false;
    });
  }

  Future<void> _open(AppPermission permission) async {
    if (_states[permission] == PermissionState.granted) return;
    // نفس مسار الشرح والطلب بتاع باقي الشاشات: حوار قصير، طلب النظام،
    // ولو بقى مقفول نهائيًا بيطلع زرار «افتح الإعدادات».
    final outcome = await askForPermission(context, permission);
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
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الأذونات')),
      body: SafeArea(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(20),
                children: <Widget>[
                  const Text(
                    'كل إذن بنطلبه في لحظته: الإشعارات بعد أول دخول، '
                    'الميكروفون وقت التسجيل، والصور وقت الإرسال. '
                    'تقدر تقفل أي إذن من إعدادات النظام في أي وقت.',
                    style: Tokens.caption,
                  ),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    color: Tokens.surface2,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(Tokens.rCard),
                      side: const BorderSide(color: Tokens.borderSubtle),
                    ),
                    child: Column(
                      children: <Widget>[
                        for (var i = 0; i < _order.length; i++) ...<Widget>[
                          if (i > 0)
                            const Divider(height: 1, color: Tokens.borderSubtle),
                          _permissionTile(_order[i]),
                        ],
                      ],
                    ),
                  ),
                  if (_xiaomi) ...<Widget>[
                    const SizedBox(height: 24),
                    Card(
                      elevation: 0,
                      color: Tokens.surface2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(Tokens.rCard),
                        side: const BorderSide(color: Tokens.borderSubtle),
                      ),
                      child: ListTile(
                        leading: const Icon(Icons.bolt_outlined,
                            color: Tokens.accentCyan),
                        title: const Text('إعدادات شاومي'),
                        subtitle: const Text(
                          'خطوتين بيمنعوا النظام إنه يقتل التطبيق في الخلفية',
                          style: Tokens.caption,
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 20),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => XiaomiGuideScreen(service: _service),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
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
        color: granted ? Tokens.success : Tokens.textMuted,
      ),
      title: Text(permissionCopy[permission]!.title),
      subtitle: Text(permissionStateLabel(state), style: Tokens.caption),
      trailing: granted
          ? const Icon(Icons.check_circle, color: Tokens.success, size: 20)
          : const Icon(Icons.chevron_right, size: 20),
      onTap: granted ? null : () => _open(permission),
    );
  }
}
