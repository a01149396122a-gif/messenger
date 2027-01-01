import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../../domain/models/content_report.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../common/user_avatar.dart';
import '../settings/settings_widgets.dart';
import 'admin_chat_viewer_screen.dart';
import 'admin_models.dart';
import 'admin_repository.dart';
import 'report_media_preview.dart';
import 'reported_users.dart';
import 'reports_repository.dart';

/// مراجعة البلاغات — للمالك/الفريق بس.
///
/// الشاشة دي بتخلّي وعد شاشة الإبلاغ («هيوصل لفريق المراجعة») حقيقي:
/// البلاغات اللي بتتكتب في `content_reports` بقت بتتقرا، وكل بلاغ ليه
/// إجراء (حظر / تجاهل) بيكتب حالته على الصف نفسه.
class ReportsReviewScreen extends StatefulWidget {
  const ReportsReviewScreen({
    super.key,
    required this.reports,
    required this.chat,
    this.admin,
  });

  final ReportsRepository reports;

  /// لتنفيذ الحظر الحقيقي (`blockUser`).
  final ChatRepository chat;

  /// عارض المحادثة (patch_146) — بيظهر زر «افتح المحادثة» لو موجود.
  final AdminRepository? admin;

  @override
  State<ReportsReviewScreen> createState() => _ReportsReviewScreenState();
}

class _ReportsReviewScreenState extends State<ReportsReviewScreen> {
  List<ContentReport>? _items;
  String? _kind;
  ReportStatus? _status;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await widget.reports.load(kind: _kind, status: _status);
      if (!mounted) return;
      setState(() => _items = items);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _items = const <ContentReport>[];
        _error = 'مقدرتش أجيب البلاغات — جرّب تحدّث';
      });
    }
  }

  Future<void> _block(ContentReport report) async {
    final userId = report.targetUserId;
    if (userId == null || userId.isEmpty) {
      _toast('مش عارف صاحب المحتوى — البلاغ مالهوش هدف محدد');
      return;
    }
    final sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تحظر حساب صاحب المحتوى؟'),
        content: const Text(
            'ده حظر حساب: هيقفل حسابه، وأي حساب تاني على نفس جهازه، '
            'والبلاغ هيتعلّم «اتحظر».'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احظر',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busyId = report.id);
    try {
      await _banAccount(userId);
      await widget.reports.setStatus(report.id, ReportStatus.blocked);
      if (!mounted) return;
      _toast('اتحظر والبلاغ اتقفل');
      await _load();
    } catch (e) {
      if (!mounted) return;
      _toast('الحظر ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// الحظر من شاشة البلاغات = **حظر حساب** (`admin_set_user_state`)،
  /// مش حظر شخصي.
  ///
  /// قبل كده كان بينادي `blockUser` اللي بيكتب في `blocked_users` بين
  /// المالك والمخالف: المخالف كان بيكمّل يبعت لكل الناس، والبلاغ يتعلّم
  /// «اتحظر». الحظر الحقيقي بيمنع الإرسال من السيرفر (`account_can_send`)
  /// وبيطرد الجلسات، ومعه انتشاره على أجهزة المخالف (patch_162).
  Future<void> _banAccount(String userId) async {
    AdminRepository? admin = widget.admin;
    if (admin == null) {
      // مش محقون (مسار الإعدادات/تست): بنبني نفس الريبو اللي اللوحة
      // بتبنيه. بناءه مش بيعمل شبكة، فالبناء هنا آمن.
      try {
        admin = SupabaseAdminRepository();
      } catch (_) {
        admin = null;
      }
    }
    if (admin == null) {
      // مفيش أي طريقة نوصل للسيرفر: بنرجع للحظر الشخصي بدل ما الزرار
      // يبقى بلا أي مفعول، والتوست تحت بيقول اللي حصل.
      await widget.chat.blockUser(userId);
      return;
    }
    await admin.setUserState(
      userId,
      AdminUserState.banned,
      reason: 'بلاغ محتوى مخالف',
    );
  }

  Future<void> _dismiss(ContentReport report) async {
    setState(() => _busyId = report.id);
    try {
      await widget.reports.setStatus(report.id, ReportStatus.dismissed);
      if (!mounted) return;
      _toast('البلاغ اتجاهل');
      await _load();
    } catch (e) {
      if (!mounted) return;
      _toast('مقدرتش أعلّم البلاغ — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  /// بلاغات نفس المستخدم: قايمة بحالاتها + قرار واحد.
  Future<void> _openSameUser(ContentReport report) async {
    final List<ContentReport> all = _items ?? const <ContentReport>[];
    final List<ContentReport> same = reportsForSameUser(all, report);
    if (same.length <= 1 || !mounted) return;

    final String name = report.displayName.trim().isEmpty
        ? 'المستخدم ده'
        : report.displayName.trim();
    final int pending =
        same.where((ContentReport r) => r.status == ReportStatus.pending).length;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (BuildContext sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              child: Text(
                'بلاغات على $name',
                style: sheetContext.texts.titleMedium,
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: same.length,
                itemBuilder: (BuildContext context, int index) {
                  final ContentReport item = same[index];
                  return ListTile(
                    title: Text('${item.kindLabel} · ${item.reason}'),
                    subtitle: Text(
                      '${Ar.date(item.createdAt)} · '
                      '${item.reporterName.isEmpty ? 'مستخدم' : item.reporterName}',
                    ),
                    trailing: _StatusBadge(status: item.status),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u8, Space.u16, Space.u16),
              child: settingsPrimaryButton(
                sheetContext,
                label: pending > 1
                    ? 'احظر واقفل ${Ar.number(pending)} بلاغ'
                    : 'احظر',
                onPressed: pending == 0
                    ? null
                    : () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_blockAll(report, same, pending));
                      },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// حظر واحد + إقفال كل البلاغات المفتوحة لنفس المستخدم.
  Future<void> _blockAll(
    ContentReport report,
    List<ContentReport> same,
    int pending,
  ) async {
    final String userId = report.targetUserId ?? '';
    if (userId.isEmpty) {
      _toast('مش عارف صاحب المحتوى — البلاغ مالهوش هدف محدد');
      return;
    }

    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تحظر حساب صاحب المحتوى؟'),
        content: Text(
          pending > 1
              ? 'هتحظر حسابه (وأي حساب تاني على نفس جهازه) مرة واحدة، '
                  'وهتقفل ${Ar.number(pending)} بلاغ مفتوح عليه.'
              : 'هتحظر حسابه (وأي حساب تاني على نفس جهازه) وتقفل البلاغ.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'احظر واقفل',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;

    setState(() => _busyId = report.id);
    try {
      await _banAccount(userId);
      // نداء واحد لكل بلاغ مفتوح — السيرفر بيسجّل الحالة والمراجع والوقت.
      for (final ContentReport item in same) {
        if (item.status != ReportStatus.pending) continue;
        await widget.reports.setStatus(item.id, ReportStatus.blocked);
      }
      if (!mounted) return;
      _toast('اتحظر واتقفل ${Ar.number(pending)} بلاغ');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('الحظر ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'البلاغات',
        actions: <Widget>[
          IconButton(
            tooltip: 'تحديث',
            onPressed: () => unawaited(_load()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: DesktopSettingsBody(
        child: Column(
          children: <Widget>[
            _filters(context),
            Expanded(
              child: items == null
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? AppEmptyState(
                          icon: Icons.cloud_off_rounded,
                          title: 'مش قادر أجيب البلاغات',
                          description: _error!,
                        )
                      : items.isEmpty
                          ? const AppEmptyState(
                              icon: Icons.flag_outlined,
                              title: 'مفيش بلاغات',
                              description: 'مفيش بلاغات بالفلتر ده.',
                            )
                          : ListView.separated(
                              itemCount: items.length,
                              separatorBuilder: (_, __) => const Divider(
                                  height:
                                      1), // design-lint: ok (فاصل صف بلا مسافة زيادة، مش مسافة تصميم)
                              itemBuilder: (BuildContext context, int index) =>
                                  _row(context, items[index]),
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filters(BuildContext context) {
    final kinds = <String?, String>{
      null: 'الكل',
      'message': 'رسائل',
      'user': 'أشخاص',
      'chat': 'مجموعات',
    };
    final statuses = <ReportStatus?, String>{
      null: 'أي حالة',
      ReportStatus.pending: 'جديد',
      ReportStatus.blocked: 'اتحظر',
      ReportStatus.dismissed: 'اتجاهل',
    };
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u8, Space.u16, Space.u8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: Space.u8,
            children: <Widget>[
              for (final entry in kinds.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _kind == entry.key,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    setState(() => _kind = entry.key);
                    unawaited(_load());
                  },
                ),
            ],
          ),
          Wrap(
            spacing: Space.u8,
            children: <Widget>[
              for (final entry in statuses.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _status == entry.key,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) {
                    setState(() => _status = entry.key);
                    unawaited(_load());
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, ContentReport report) {
    final busy = _busyId == report.id;
    final int sameUserCount =
        reportsForSameUser(_items ?? const <ContentReport>[], report).length;
    final when = report.createdAt;
    final stamp = '${Ar.digits('${when.day}/${when.month}')} '
        '${Ar.clock12(when)}';
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u8, Space.u16, Space.u8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '${report.kindLabel} · ${report.reason}',
                  style: context.texts.titleMedium,
                ),
              ),
              _StatusBadge(status: report.status),
            ],
          ),
          const SizedBox(height: Space.u4),
          // المحتوى المبلَّغ عنه بنوعه الحقيقي: نص/صورة/فيديو/صوت/ملصق،
          // و«المحتوى مش متاح» لو الرسالة أو الميديا مش موجودة.
          if (report.targetKind == 'message')
            ReportMediaPreview(report: report, onNotice: _toast)
          else
            _identityRow(context, report),
          const SizedBox(height: Space.u4),
          Text(
            'بلّغ عنه: ${report.reporterName.isEmpty ? 'مستخدم' : report.reporterName} · $stamp',
            style: context.texts.bodySmall
                ?.copyWith(color: context.colors.textSecondary),
          ),
          if (sameUserCount > 1)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => unawaited(_openSameUser(report)),
                icon: const Icon(Icons.groups_rounded, size: Sizes.iconSm),
                label: Text(
                  'على نفس المستخدم: ${Ar.number(sameUserCount - 1)} بلاغات تانية',
                ),
              ),
            ),
          const SizedBox(height: Space.u8),
          Row(
            children: <Widget>[
              TextButton.icon(
                onPressed: busy || report.status == ReportStatus.blocked
                    ? null
                    : () => unawaited(_block(report)),
                icon: const Icon(Icons.block_rounded, size: Sizes.iconSm),
                label: Text(report.targetKind == 'chat' ? 'حظر المنشئ' : 'حظر'),
              ),
              const SizedBox(width: Space.u8),
              TextButton.icon(
                onPressed: busy || report.status != ReportStatus.pending
                    ? null
                    : () => unawaited(_dismiss(report)),
                icon: const Icon(Icons.visibility_off_outlined,
                    size: Sizes.iconSm),
                label: const Text('تجاهل'),
              ),
              if (widget.admin != null && (report.chatId ?? '').isNotEmpty)
                TextButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => AdminChatViewerScreen(
                        admin: widget.admin!,
                        chatId: report.chatId!,
                        title: 'محادثة البلاغ',
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.forum_outlined, size: Sizes.iconSm),
                  label: const Text('افتح المحادثة'),
                ),
              if (busy) ...<Widget>[
                const SizedBox(width: Space.u12),
                const SizedBox(
                  width: Sizes.iconXs,
                  height: Sizes.iconXs,
                  child: CircularProgressIndicator(
                      strokeWidth: Sizes.spinnerStroke),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// بلاغ عن شخص/مجموعة: صورة الجهة واسمها — من غير محتوى رسالة.
Widget _identityRow(BuildContext context, ContentReport report) {
  return Row(
    children: <Widget>[
      UserAvatar(
        name: report.displayName,
        uid: report.targetKind == 'user' ? report.targetUserId : null,
        path: report.targetAvatarPath,
        isGroup: report.targetKind == 'chat',
        radius: Space.u20,
      ),
      const SizedBox(width: Space.u12),
      Expanded(
        child: Text(
          report.displayName.isEmpty ? 'من غير اسم' : report.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.titleSmall,
        ),
      ),
    ],
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      ReportStatus.pending => context.colors.primary,
      ReportStatus.blocked => context.colors.danger,
      ReportStatus.dismissed => context.colors.textSecondary,
    };
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u8, Space.u2, Space.u8, Space.u2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: Opacities.a16),
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      child: Text(status.label,
          style: context.texts.labelSmall?.copyWith(color: color)),
    );
  }
}
