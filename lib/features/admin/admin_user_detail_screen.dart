import 'dart:async';

import 'package:flutter/material.dart';

import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'admin_blocked_phones_screen.dart';
import 'admin_chats_tab.dart';
import 'admin_models.dart';
import 'admin_repository.dart';

/// تفاصيل مستخدم + إجراءات الإدارة: حظر/فك حظر، تعليق/فك تعليق، مسح الجلسات.
///
/// كل إجراء بيسأل الأول (وبياخد سبب اختياري للحظر والتعليق)، وبعدين
/// بينادي السيرفر، وبعدين بيعيد قراءة التفاصيل — فالحالة اللي بتظهر بعد
/// الضغط هي اللي على السيرفر فعلًا، مش وعد في الشاشة.
class AdminUserDetailScreen extends StatefulWidget {
  const AdminUserDetailScreen({
    super.key,
    required this.admin,
    required this.userId,
    this.initial,
    this.canModerate = false,
  });

  final AdminRepository admin;
  final String userId;

  /// الصف اللي جاي من القايمة — بيتعرض فورًا لحد ما التفاصيل توصل.
  final AdminUser? initial;

  /// المالك بس اللي بيحظر/يعلّق/يمسح جلسات (patch_149). المشرف بيشوف
  /// التفاصيل بس، والأزرار مابتظهرش أصلًا مش بتتقفل.
  final bool canModerate;

  @override
  State<AdminUserDetailScreen> createState() => _AdminUserDetailScreenState();
}

class _AdminUserDetailScreenState extends State<AdminUserDetailScreen> {
  AdminUserDetail? _detail;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final AdminUserDetail? detail = await widget.admin.userDetail(widget.userId);
      if (!mounted) return;
      setState(() => _detail = detail);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مقدرتش أجيب تفاصيل المستخدم — جرّب تحدّث');
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    required bool destructive,
  }) async {
    final bool? sure = await showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          if (destructive)
            destructiveTextButton(
              dialogContext,
              label: action,
              onPressed: () => Navigator.of(dialogContext).pop(true),
            )
          else
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(action),
            ),
        ],
      ),
    );
    return sure == true;
  }

  /// سبب اختياري. `null` = المستخدم لغى، سلسلة فاضية = من غير سبب.
  Future<String?> _askReason({
    required String title,
    required String hint,
  }) =>
      showAppDialog<String>(
        context: context,
        builder: (BuildContext dialogContext) =>
            _ReasonDialog(title: title, hint: hint),
      );

  Future<void> _applyState(AdminUserState next) async {
    final AdminUserState current =
        _detail?.user.state ?? widget.initial?.state ?? AdminUserState.active;
    final bool blocked = next != AdminUserState.active;
    final String action = switch (next) {
      AdminUserState.banned =>
        current == AdminUserState.banned ? 'فك الحظر' : 'احظر',
      AdminUserState.suspended =>
        current == AdminUserState.suspended ? 'فك التعليق' : 'علّق',
      AdminUserState.active =>
        current == AdminUserState.banned ? 'فك الحظر' : 'فك التعليق',
    };
    final String title = switch (next) {
      AdminUserState.banned => 'تحظر الحساب؟',
      AdminUserState.suspended => 'تعلّق الحساب؟',
      AdminUserState.active => 'ترجّع الحساب نشط؟',
    };
    final String body = switch (next) {
      AdminUserState.banned =>
        'الحظر بيمنع الإرسال وبيطلّع المستخدم من كل أجهزته.',
      AdminUserState.suspended =>
        'التعليق بيمنع الإرسال وبيطلّع المستخدم من كل أجهزته.',
      AdminUserState.active => 'الحساب هيرجع يبعت ويستقبل عادي.',
    };

    final bool sure = await _confirm(
      title: title,
      body: body,
      action: action,
      destructive: blocked,
    );
    if (!sure || !mounted) return;

    String? reason;
    if (blocked) {
      reason = await _askReason(
        title: next == AdminUserState.banned
            ? 'سبب الحظر (اختياري)'
            : 'سبب التعليق (اختياري)',
        hint: 'بيتسجّل مع القرار',
      );
      if (reason == null || !mounted) return;
    }

    setState(() => _busy = true);
    try {
      await widget.admin.setUserState(widget.userId, next, reason: reason);
      if (!mounted) return;
      _toast('اتكتب على السيرفر');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('الإجراء ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearSessions() async {
    final bool sure = await _confirm(
      title: 'تمسح جلسات المستخدم؟',
      body: 'كل الأجهزة هتتطلّع بره الحساب، وتوكنات الإشعارات هتتشال.',
      action: 'امسح',
      destructive: true,
    );
    if (!sure || !mounted) return;

    setState(() => _busy = true);
    try {
      final int count = await widget.admin.clearSessions(widget.userId);
      if (!mounted) return;
      _toast('اتمسحت ${Ar.number(count)} جلسة');
      await _load();
    } catch (_) {
      if (!mounted) return;
      _toast('مسح الجلسات ماحصلش — جرّب تاني');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final AdminUserDetail? detail = _detail;
    final AdminUser user = detail?.user ?? widget.initial ?? _fallback;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: const SettingsAppBar('تفاصيل المستخدم'),
      body: DesktopSettingsBody(
        child: ListView(
          padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
          children: <Widget>[
            _header(context, user),
            if (_error != null)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16,
                  Space.u8,
                  Space.u16,
                  Space.u8,
                ),
                child: AppEmptyState(
                  icon: Icons.cloud_off_rounded,
                  title: 'مش قادر أجيب التفاصيل',
                  description: _error!,
                  isError: true,
                  actionLabel: 'حاول تاني',
                  onAction: () => unawaited(_load()),
                ),
              ),
            if (detail != null) ...<Widget>[
              const SizedBox(height: Space.u8),
              _info(context, detail),
              const SizedBox(height: Space.u16),
              const SettingsSectionLabel('الإجراءات'),
              if (!widget.canModerate)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16,
                    Space.u0,
                    Space.u16,
                    Space.u8,
                  ),
                  child: settingsErrorBar(
                    context,
                    'الحظر والإجراءات دي للمالك بس — إنت بتشوف التفاصيل '
                    'قراءة فقط.',
                  ),
                ),
              if (widget.canModerate)
                SettingsCard(
                children: <Widget>[
                  SettingsTile(
                    icon: Icons.block_rounded,
                    title: user.state == AdminUserState.banned
                        ? 'فك الحظر'
                        : 'حظر الحساب',
                    subtitle: user.state == AdminUserState.banned
                        ? 'الحساب محظور دلوقتي — ده هيرجّعه'
                        : 'يمنع الإرسال ويطلّع من كل الأجهزة',
                    titleColor: user.state == AdminUserState.banned
                        ? null
                        : settingsDanger(context),
                    iconColor: user.state == AdminUserState.banned
                        ? null
                        : settingsDanger(context),
                    showChevron: false,
                    onTap: _busy
                        ? null
                        : () => unawaited(_applyState(
                              user.state == AdminUserState.banned
                                  ? AdminUserState.active
                                  : AdminUserState.banned,
                            )),
                  ),
                  SettingsTile(
                    icon: Icons.pause_circle_outline_rounded,
                    title: user.state == AdminUserState.suspended
                        ? 'فك التعليق'
                        : 'تعليق الحساب',
                    subtitle: user.state == AdminUserState.suspended
                        ? 'الحساب معلَّق دلوقتي — ده هيرجّعه'
                        : 'منع مؤقت للإرسال مع طرد الجلسات',
                    showChevron: false,
                    onTap: _busy
                        ? null
                        : () => unawaited(_applyState(
                              user.state == AdminUserState.suspended
                                  ? AdminUserState.active
                                  : AdminUserState.suspended,
                            )),
                  ),
                  SettingsTile(
                    icon: Icons.phone_disabled_rounded,
                    title: 'أرقام ممنوعة من التسجيل',
                    subtitle: 'منع رقم من إنشاء حساب جديد',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            AdminBlockedPhonesScreen(admin: widget.admin),
                      ),
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.forum_outlined,
                    title: 'شوف محادثاته',
                    subtitle: 'بحث في المحادثات باسمه — قراءة فقط ومسجّلة',
                    showChevron: false,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          backgroundColor:
                              Theme.of(context).scaffoldBackgroundColor,
                          appBar: const SettingsAppBar('محادثات المستخدم'),
                          body: AdminChatsTab(
                            admin: widget.admin,
                            initialQuery: user.username,
                          ),
                        ),
                      ),
                    ),
                  ),
                  SettingsTile(
                    icon: Icons.logout_rounded,
                    title: 'مسح الجلسات',
                    subtitle: 'تسجيل خروج من كل الأجهزة',
                    showChevron: false,
                    onTap: _busy ? null : () => unawaited(_clearSessions()),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static const AdminUser _fallback = AdminUser(
    id: '',
    displayName: 'مستخدم',
    username: '—',
  );

  Widget _header(BuildContext context, AdminUser user) {
    final Color stateColor = switch (user.state) {
      AdminUserState.active => context.colors.success,
      AdminUserState.suspended => context.colors.warning,
      AdminUserState.banned => context.colors.danger,
    };
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        Space.u16,
        Space.u16,
        Space.u16,
        Space.u8,
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: Sizes.avatarMd,
            height: Sizes.avatarMd,
            decoration: BoxDecoration(
              color: context.colors.selectedRowBg,
              borderRadius: BorderRadius.circular(Radii.r16),
            ),
            alignment: Alignment.center,
            child: Text(user.initial, style: context.texts.headlineSmall),
          ),
          const SizedBox(width: Space.u12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(user.name, style: context.texts.titleMedium),
                Text(
                  user.email == null
                      ? user.handle
                      : '\u2066${user.handle} · ${user.email}\u2069',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodySmall
                      ?.copyWith(color: context.colors.textSecondary),
                ),
              ],
            ),
          ),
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
    );
  }

  Widget _info(BuildContext context, AdminUserDetail detail) {
    final AdminUser user = detail.user;
    String date(DateTime? value) => value == null ? '—' : Ar.date(value);
    String count(int value) => Ar.number(value);
    return SettingsCard(
      children: <Widget>[
        SettingsTile(
          icon: Icons.event_rounded,
          title: 'تاريخ التسجيل',
          value: date(user.createdAt),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.visibility_outlined,
          title: 'آخر ظهور',
          value: date(user.lastSeenAt),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'الرسايل',
          value: count(user.messages),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.forum_outlined,
          title: 'المحادثات',
          value: count(detail.chats),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.flag_outlined,
          title: 'بلاغات ضده',
          value: count(detail.reportsAgainst),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.outlined_flag_rounded,
          title: 'بلاغات منه',
          value: count(detail.reportsBy),
          showChevron: false,
        ),
        SettingsTile(
          icon: Icons.devices_rounded,
          title: 'الأجهزة المسجّلة',
          value: count(detail.devices),
          showChevron: false,
        ),
        if (user.reason != null)
          SettingsTile(
            icon: Icons.notes_rounded,
            title: 'سبب الحالة',
            subtitle: user.reason,
            showChevron: false,
            subtitleMaxLines: 3,
          ),
      ],
    );
  }
}

/// حوار سبب الحظر/التعليق.
///
/// الـcontroller ملك الحوار نفسه: لما الحوار بيتقفل بيتصفّر معاه، فمفيش
/// استخدام لـcontroller بعد التخلص منه أثناء أنيميشن القفل.
class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({required this.title, required this.hint});

  final String title;
  final String hint;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 200,
        buildCounter: (BuildContext context,
                {required int currentLength,
                required bool isFocused,
                required int? maxLength}) =>
            null,
        decoration: settingsFieldDecoration(context, hintText: widget.hint),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إلغاء'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: const Text('كمّل'),
        ),
      ],
    );
  }
}
