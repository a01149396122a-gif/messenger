import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import '../../domain/models/app_user.dart';
import 'admin_chats_tab.dart';
import 'admin_remote_config_tab.dart';
import 'admin_reports_tab.dart';
import 'admin_repository.dart';
import 'admin_stats_tab.dart';
import 'admin_users_tab.dart';
import 'reports_repository.dart';

/// لوحة تحكم المالك — الشاشة اللي بتفتح من صف «لوحة التحكم» في الإعدادات.
///
/// أربع تابات: المستخدمين، البلاغات، إعدادات عن بعد، إحصاءات. كل تاب
/// بيمشي على RPC في `patch_141` (والبلاغات على `patch_136` الموجود)،
/// والسيرفر هو اللي بيتحقق من الصلاحية — الشاشة بتخفي نفسها للمشرفين
/// بس، لكن الإخفاء ده راحة استخدام مش حماية.
///
/// لو الدالة مش منشورة أو الاستعلام فشل: الشاشة ما بتظهرش (اختفاء هادي،
/// زي صف البلاغات) — مفيش كراش ولا شاشة فاضية بتوعد بحاجة مش موجودة.
class AdminConsoleScreen extends StatefulWidget {
  const AdminConsoleScreen({
    super.key,
    required this.chat,
    this.admin,
    this.reports,
    this.me,
  });

  /// مطلوب لشاشة مراجعة البلاغات (الحظر الحقيقي عبر `blockUser`).
  final ChatRepository chat;

  /// صاحب الجلسة — عشان محادثاته هو تتفتح عادية من تاب المحادثات.
  final AppUser? me;

  /// ريبو الإدارة — بيتحقن في التست.
  final AdminRepository? admin;

  /// ريبو البلاغات — بيتحقن في التست.
  final ReportsRepository? reports;

  @override
  State<AdminConsoleScreen> createState() => _AdminConsoleScreenState();
}

class _AdminConsoleScreenState extends State<AdminConsoleScreen> {
  late final AdminRepository _admin = widget.admin ?? SupabaseAdminRepository();
  /// ريبو البلاغات بيتبني وقت الحاجة (جوّه تاب البلاغات) مش وقت بناء
  /// الشاشة: بناء `SupabaseReportsRepository` بيلزمه Supabase مهيّأ،
  /// والشاشة المفروض ما تقعش لو حاجة زي دي مش جاهزة.
  ReportsRepository? get _reports => widget.reports;

  bool _checked = false;
  bool _allowed = false;
  String _role = '';

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    bool allowed;
    String role = '';
    try {
      allowed = await _admin.isAdmin();
      if (allowed) role = await _admin.myRole();
    } catch (_) {
      allowed = false;
    }
    if (!mounted) return;
    setState(() {
      _allowed = allowed;
      _role = role;
      _checked = true;
    });
  }

  /// الإعدادات عن بعد للمالك بس (نفس شرط `admin_remote_config_set` على
  /// السيرفر). المشرف بيشوف التاب ويقرا القيم، بس مايعدلش.

  @override
  Widget build(BuildContext context) {
    if (!_checked) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    if (!_allowed) return const SizedBox.shrink();

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        appBar: const SettingsAppBar('لوحة التحكم'),
        body: Column(
          children: <Widget>[
            TabBar(
              // أربع تابات عربية في 412 بتزنق العنوان؛ scrollable بيخلي
              // كل تاب ياخد عرضه الطبيعي بدل القص.
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: context.colors.primary,
              unselectedLabelColor: context.colors.textSecondary,
              indicatorColor: context.colors.primary,
              dividerColor: context.colors.border,
              labelStyle: context.texts.labelMedium,
              labelPadding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u4,
              ),
              tabs: const <Widget>[
                Tab(text: 'المستخدمين'),
                Tab(text: 'البلاغات'),
                Tab(text: 'إعدادات عن بعد'),
                Tab(text: 'المحادثات'),
                Tab(text: 'إحصاءات'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: <Widget>[
                  AdminUsersTab(admin: _admin, canModerate: _role == 'owner'),
                  AdminReportsTab(
                    chat: widget.chat,
                    reports: _reports,
                    admin: _admin,
                  ),
                  AdminRemoteConfigTab(
                    admin: _admin,
                    canWrite: _role == 'owner',
                    role: _role,
                  ),
                  AdminChatsTab(
                    admin: _admin,
                    chat: widget.chat,
                    me: widget.me,
                    showAccessLog: _role == 'owner',
                    canModerate: _role == 'owner',
                  ),
                  AdminStatsTab(admin: _admin),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
