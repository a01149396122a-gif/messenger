import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../domain/models/content_report.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'admin_repository.dart';
import 'reported_users.dart';
import 'reports_repository.dart';
import 'reports_review_screen.dart';

/// تاب «البلاغات»: مدخل لشاشة المراجعة الموجودة (`ReportsReviewScreen`).
///
/// الشاشة دي مش معاد بناؤها: التاب بيفتحها زي ما هي، بنفس الريبو ونفس
/// شاشة الحظر (`blockUser`). اللي بيفتح من هنا هو نفس اللي بيفتح من صف
/// «البلاغات» في الإعدادات — مفيش نسختين بيتفرّقوا مع الوقت.
class AdminReportsTab extends StatefulWidget {
  const AdminReportsTab({
    super.key,
    required this.chat,
    this.reports,
    this.admin,
  });

  final ChatRepository chat;
  /// لو مش محقون، الشاشة بتبني الريبو الحقيقي وقت الفتح.
  final ReportsRepository? reports;

  /// عارض المحادثة — بيوصل زر «افتح المحادثة» في شاشة المراجعة.
  final AdminRepository? admin;

  @override
  State<AdminReportsTab> createState() => _AdminReportsTabState();
}

class _AdminReportsTabState extends State<AdminReportsTab> {
  List<ReportedUser>? _top;

  @override
  void initState() {
    super.initState();
    unawaited(_loadTop());
  }

  /// «الأكتر بلاغات»: تجميع محلي لنتيجة `admin_reports_feed` — مفيش أي
  /// استعلام زيادة على السيرفر.
  Future<void> _loadTop() async {
    try {
      final ReportsRepository repo =
          widget.reports ?? SupabaseReportsRepository();
      final List<ContentReport> items = await repo.load();
      final List<ReportedUser> grouped = groupReportsByUser(items)
          .where((ReportedUser u) => u.total > 1)
          .take(5)
          .toList(growable: false);
      if (!mounted) return;
      setState(() => _top = grouped);
    } catch (_) {
      if (!mounted) return;
      setState(() => _top = const <ReportedUser>[]);
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<ReportedUser>? top = _top;
    return ListView(
      padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u16,
            Space.u16,
            Space.u8,
          ),
          child: Text(
            'بلاغات المستخدمين بتوصل هنا: كل بلاغ ليه إجراء بيكتب حالته '
            'على السيرفر (حظر صاحب المحتوى أو تجاهل البلاغ).',
            style: context.texts.bodySmall
                ?.copyWith(color: context.colors.textSecondary),
          ),
        ),
        const SettingsSectionLabel('المراجعة'),
        SettingsCard(
          children: <Widget>[
            SettingsTile(
              icon: Icons.flag_rounded,
              title: 'افتح مراجعة البلاغات',
              subtitle: 'البلاغات الجديدة والمقفولة، مع الحظر والتجاهل',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReportsReviewScreen(
                    reports: widget.reports ?? SupabaseReportsRepository(),
                    chat: widget.chat,
                    admin: widget.admin,
                  ),
                ),
              ),
            ),
          ],
        ),
        if (top != null && top.isNotEmpty) ...<Widget>[
          const SettingsSectionLabel('الأكتر بلاغات'),
          SettingsCard(
            children: <Widget>[
              for (final ReportedUser user in top)
                SettingsTile(
                  icon: Icons.report_problem_outlined,
                  title: user.name,
                  subtitle: '${Ar.number(user.total)} بلاغ · '
                      '${Ar.number(user.pending)} مفتوح',
                  value: Ar.number(user.total),
                  showChevron: false,
                ),
            ],
          ),
        ],
      ],
    );
  }
}
