import 'dart:async';

import 'package:flutter/material.dart';

import '../settings/settings_widgets.dart';
import 'owner_console_repository.dart';
import 'owner_console_screen.dart';

/// صف «لوحة تحكم المالك» في الإعدادات.
///
/// الظهور نفسه محكوم بالسيرفر: `rpc('is_app_owner')`. لأي حد تاني — أو لو
/// الاستدعاء فشل أصلًا — الودجت بترجع صفر ارتفاع، فشاشة الإعدادات بتفضل
/// بالظبط زي ما هي لأي مستخدم عادي.
///
/// الفحص هنا للعرض بس. البوابة الحقيقية جوه [OwnerConsoleScreen] وفي سياسات
/// RLS: الصف بيختفي من القايمة، والشاشة بترفض، والسيرفر بيرفض الكتابة.
class OwnerConsoleEntry extends StatefulWidget {
  const OwnerConsoleEntry({super.key, this.repository});

  final OwnerConsoleRepository? repository;

  @override
  State<OwnerConsoleEntry> createState() => _OwnerConsoleEntryState();
}

class _OwnerConsoleEntryState extends State<OwnerConsoleEntry> {
  late final OwnerConsoleRepository _repo =
      widget.repository ?? SupabaseOwnerConsoleRepository();

  bool _visible = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    bool owner = false;
    try {
      owner = await _repo.verifyIsOwner();
    } catch (_) {
      owner = false;
    }
    if (!mounted || !owner) return;
    setState(() => _visible = true);
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SettingsSectionLabel('الإدارة'),
        SettingsCard(children: <Widget>[
          SettingsTile(
            icon: Icons.admin_panel_settings_outlined,
            title: 'لوحة تحكم المالك',
            subtitle: 'الإعدادات الحية لكل المستخدمين وسجل الأعطال',
            onTap: () => Navigator.of(context).push(
              OwnerConsoleScreen.route(repository: widget.repository),
            ),
          ),
        ]),
      ],
    );
  }
}
