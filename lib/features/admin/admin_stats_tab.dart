import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// تاب «الإحصاءات»: أعداد القراءة فقط (مستخدمين، محادثات، رسايل، بلاغات
/// معلّقة، محظورين، معلَّقين).
///
/// كل رقم جاي من `admin_stats()` — استعلامات count على السيرفر. الشاشة
/// ما بتكتبش حاجة، ومفيش إجراء فيها غير التحديث.
class AdminStatsTab extends StatefulWidget {
  const AdminStatsTab({super.key, required this.admin});

  final AdminRepository admin;

  @override
  State<AdminStatsTab> createState() => _AdminStatsTabState();
}

class _AdminStatsTabState extends State<AdminStatsTab> {
  AdminStats? _stats;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final AdminStats stats = await widget.admin.stats();
      if (!mounted) return;
      setState(() => _stats = stats);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مقدرتش أجيب الإحصاءات — جرّب تحدّث');
    }
  }

  @override
  Widget build(BuildContext context) {
    final AdminStats? stats = _stats;
    if (stats == null) {
      return _error == null
          ? const Center(child: CircularProgressIndicator())
          : AppEmptyState(
              icon: Icons.cloud_off_rounded,
              title: 'مش قادر أجيب الإحصاءات',
              description: _error!,
              isError: true,
              actionLabel: 'حاول تاني',
              onAction: () => unawaited(_load()),
            );
    }

    return ListView(
      padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u16,
            Space.u12,
            Space.u16,
            Space.u8,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'أرقام القراءة فقط من السيرفر — مفيش أي كتابة هنا.',
                  style: context.texts.bodySmall
                      ?.copyWith(color: context.colors.textSecondary),
                ),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => unawaited(_load()),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        const SettingsSectionLabel('النشاط'),
        SettingsCard(
          children: <Widget>[
            _row(context, Icons.people_alt_rounded, 'المستخدمين', stats.users),
            _row(context, Icons.forum_rounded, 'المحادثات', stats.chats),
            _row(context, Icons.chat_rounded, 'الرسايل', stats.messages),
            _row(context, Icons.flag_rounded, 'بلاغات معلّقة',
                stats.pendingReports),
          ],
        ),
        const SettingsSectionLabel('حالة الحسابات'),
        SettingsCard(
          children: <Widget>[
            _row(context, Icons.block_rounded, 'محظورين', stats.banned),
            _row(context, Icons.pause_circle_outline_rounded, 'معلَّقين',
                stats.suspended),
          ],
        ),
      ],
    );
  }

  Widget _row(BuildContext context, IconData icon, String title, int value) {
    return SettingsTile(
      icon: icon,
      title: title,
      value: Ar.number(value),
      showChevron: false,
    );
  }
}
