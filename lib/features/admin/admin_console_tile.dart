import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../settings/settings_widgets.dart';
import '../../domain/models/app_user.dart';
import 'admin_console_screen.dart';
import 'admin_repository.dart';
import 'reports_repository.dart';

/// صف «لوحة التحكم» في الإعدادات — بيظهر للمالك/الإدارة بس.
///
/// نفس فكرة [AdminReportsTile]: الفحص بيحصل مرة واحدة عند أول بناء
/// (`is_app_staff()` على السيرفر)، ولو الدالة لسه ما اتنشرتش أو الاستعلام
/// فشل → الصف مايظهرش (مفيش خطأ ولا صف بيفتح على الفاضي).
///
/// الملف في حاله لوحده عشان `settings_screen.dart` ياخده بسطر واحد،
/// والمدخل نفسه بيتسلّم كباتش منفصل (الملف مش بتاعنا).
class AdminConsoleTile extends StatefulWidget {
  const AdminConsoleTile({
    super.key,
    required this.chat,
    this.admin,
    this.reports,
    this.checker,
    this.me,
  });

  /// صاحب الجلسة — بيتسلّم للوحة عشان محادثاته تتفتح عادية.
  final AppUser? me;

  final ChatRepository chat;

  /// ريبو الإدارة — بيتحقن في التست.
  final AdminRepository? admin;

  /// ريبو البلاغات — بيتحقن في التست.
  final ReportsRepository? reports;

  /// فحص الصلاحية — بيتحقن في التست بدل الشبكة.
  final Future<bool> Function()? checker;

  @override
  State<AdminConsoleTile> createState() => _AdminConsoleTileState();
}

class _AdminConsoleTileState extends State<AdminConsoleTile> {
  late final AdminRepository _admin = widget.admin ?? SupabaseAdminRepository();
  bool _isAdmin = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    bool allowed;
    try {
      allowed = await (widget.checker?.call() ?? _admin.isAdmin());
    } catch (_) {
      allowed = false;
    }
    if (!mounted) return;
    setState(() {
      _isAdmin = allowed;
      _checked = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || !_isAdmin) return const SizedBox.shrink();
    return SettingsTile(
      icon: Icons.admin_panel_settings_outlined,
      title: 'لوحة التحكم',
      subtitle: 'المستخدمين، البلاغات، الإعدادات عن بعد، والإحصاءات',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AdminConsoleScreen(
            chat: widget.chat,
            admin: _admin,
            reports: widget.reports,
            me: widget.me,
          ),
        ),
      ),
    );
  }
}
