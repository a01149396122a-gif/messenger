import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'admin_repository.dart';
import 'reports_repository.dart';
import 'reports_review_screen.dart';

/// تاب «البلاغات»: مدخل لشاشة المراجعة الموجودة (`ReportsReviewScreen`).
///
/// الشاشة دي مش معاد بناؤها: التاب بيفتحها زي ما هي، بنفس الريبو ونفس
/// شاشة الحظر (`blockUser`). اللي بيفتح من هنا هو نفس اللي بيفتح من صف
/// «البلاغات» في الإعدادات — مفيش نسختين بيتفرّقوا مع الوقت.
class AdminReportsTab extends StatelessWidget {
  const AdminReportsTab({
    super.key,
    required this.chat,
    this.reports,
    this.admin,
  });

  final ChatRepository chat;
  /// لو مش محقون، الشاشة بتبني الريبو الحقيقي وقت الفتح.
  final ReportsRepository? reports;

  /// عارض المحادثة — بيوصّل زر «افتح المحادثة» في شاشة المراجعة.
  final AdminRepository? admin;

  @override
  Widget build(BuildContext context) {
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
                    reports: reports ?? SupabaseReportsRepository(),
                    chat: chat,
                    admin: admin,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
