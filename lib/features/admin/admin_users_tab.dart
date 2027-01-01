import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_models.dart';
import 'admin_repository.dart';
import 'admin_user_detail_screen.dart';

/// تاب «المستخدمين»: بحث + قايمة + فتح مستخدم.
///
/// كل صف بييجي من `admin_users_search` (اسم، يوزرنيم، إيميل، تاريخ
/// التسجيل، آخر ظهور، عدد الرسايل، حالة الحساب). البحث بيتبعت للسيرفر
/// زي ما هو — مفيش فلترة محلية بتوعد بنتايج مش موجودة.
class AdminUsersTab extends StatefulWidget {
  const AdminUsersTab({
    super.key,
    required this.admin,
    this.canModerate = false,
  });

  final AdminRepository admin;

  /// المالك بس اللي بيحظر/يعلّق/يمسح جلسات — المشرف بيشوف بس.
  final bool canModerate;

  @override
  State<AdminUsersTab> createState() => _AdminUsersTabState();
}

class _AdminUsersTabState extends State<AdminUsersTab> {
  final TextEditingController _query = TextEditingController();
  List<AdminUser>? _items;
  String? _error;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final int request = ++_request;
    setState(() => _error = null);
    try {
      final List<AdminUser> items = await widget.admin.searchUsers(_query.text);
      if (!mounted || request != _request) return;
      setState(() => _items = items);
    } catch (_) {
      if (!mounted || request != _request) return;
      setState(() {
        _items = const <AdminUser>[];
        _error = 'مقدرتش أجيب المستخدمين — جرّب تحدّث';
      });
    }
  }

  Future<void> _open(AdminUser user) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdminUserDetailScreen(
          admin: widget.admin,
          userId: user.id,
          initial: user,
          canModerate: widget.canModerate,
        ),
      ),
    );
    // الحظر/التعليق/مسح الجلسات بيتكتبوا على السيرفر، والقايمة بقت
    // لازم تعرض الحالة الجديدة — مش تسيب الصف القديم.
    if (mounted) unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final List<AdminUser>? items = _items;
    return Column(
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
                child: TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => unawaited(_load()),
                  decoration: settingsFieldDecoration(
                    context,
                    hintText: 'ابحث بالاسم أو اليوزرنيم أو الإيميل',
                    suffixIcon: IconButton(
                      tooltip: 'بحث',
                      onPressed: () => unawaited(_load()),
                      icon: const Icon(Icons.search_rounded),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => unawaited(_load()),
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? AppEmptyState(
                      icon: Icons.cloud_off_rounded,
                      title: 'مش قادر أجيب المستخدمين',
                      description: _error!,
                      isError: true,
                      actionLabel: 'حاول تاني',
                      onAction: () => unawaited(_load()),
                    )
                  : items.isEmpty
                      ? const AppEmptyState(
                          icon: Icons.person_search_rounded,
                          title: 'مفيش نتايج',
                          description: 'مفيش مستخدم مطابق للبحث ده.',
                        )
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) => Divider(
                            height: Sizes.hairlineDivider,
                            thickness: Sizes.hairlineDivider,
                            color: context.colors.border,
                          ),
                          itemBuilder: (BuildContext context, int index) =>
                              _row(context, items[index]),
                        ),
        ),
      ],
    );
  }

  Widget _row(BuildContext context, AdminUser user) {
    final Color stateColor = switch (user.state) {
      AdminUserState.active => context.colors.success,
      AdminUserState.suspended => context.colors.warning,
      AdminUserState.banned => context.colors.danger,
    };
    final String joined =
        user.createdAt == null ? '—' : Ar.date(user.createdAt!);
    final String seen =
        user.lastSeenAt == null ? '—' : Ar.dayLabel(user.lastSeenAt!);
    return InkWell(
      onTap: () => unawaited(_open(user)),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u12,
          Space.u16,
          Space.u12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Container(
              width: Sizes.avatarChatHeader,
              height: Sizes.avatarChatHeader,
              decoration: BoxDecoration(
                color: context.colors.selectedRowBg,
                borderRadius: BorderRadius.circular(Radii.r10),
              ),
              alignment: Alignment.center,
              child: Text(user.initial, style: context.texts.titleMedium),
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    user.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.titleMedium,
                  ),
                  Text(
                    user.email == null
                        ? user.handle
                        : '\u2066${user.handle} · ${user.email}\u2069',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                  const SizedBox(height: Space.u2),
                  Text(
                    'انضم $joined · آخر ظهور $seen · '
                    '${Ar.number(user.messages)} رسالة',
                    maxLines: 2,
                    style: context.texts.bodySmall
                        ?.copyWith(color: context.colors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.u8),
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u8,
                Space.u2,
                Space.u8,
                Space.u2,
              ),
              decoration: BoxDecoration(
                color: stateColor.withValues(alpha: Opacities.a16),
                borderRadius: BorderRadius.circular(Radii.r8),
              ),
              child: Text(
                user.state.label,
                style: context.texts.labelSmall?.copyWith(color: stateColor),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
