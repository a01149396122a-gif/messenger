import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/offline_error.dart';
import '../../data/permission_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import '../../widgets/app_empty_state.dart';
import '../../widgets/offline_strip.dart';
import '../settings/settings_widgets.dart';
import 'permission_prompt.dart';

/// قسم الأذونات في البروفايل: حالة كل إذن، وطريق مباشر لإعدادات النظام.
///
/// الحالة بتتقرأ من النظام كل مرة الشاشة تظهر، وكل مرة نرجع من الإعدادات —
/// عشان لو المستخدم فعّل الإذن من هناك يبان فورًا.
///
/// الشكل من جدول ٨: كارت لكل إذن بحد ملوّن حسب الحالة (نجاح/تحذير)، أيقونة
/// في مربع، شارة حالة، وزرار تفعيل بارتفاع لمس كامل.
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
    AppPermission.camera,
  ];

  final Map<AppPermission, PermissionState?> _states =
      <AppPermission, PermissionState?>{};
  bool _loading = true;

  /// فشل قراءة الحالة من النظام: بيتعرض كارت تحذير بدل شاشة فاضية.
  Object? _error;

  /// الأذونات اللي قراءة حالتها فشلت (null على منصة بتفهم الأذونات).
  final Set<AppPermission> _failedReads = <AppPermission>{};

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
    try {
      for (final permission in _order) {
        states[permission] = await _service.refresh(permission);
      }
    } catch (error) {
      // الحالة مش معروفة: بنقول للمستخدم بدل ما نسيب الشاشة على «بتحمّل»
      // للأبد، وبنحفظ الحالات اللي قُرأت فعلًا.
      if (!mounted) return;
      setState(() {
        _states.addAll(states);
        _error = error;
        _loading = false;
      });
      return;
    }
    final supported = await _service.supported;
    if (!mounted) return;
    setState(() {
      _states
        ..clear()
        ..addAll(states);
      _failedReads
        ..clear()
        ..addAll(
          supported
              ? states.entries
                  .where((entry) => entry.value == null)
                  .map((entry) => entry.key)
              : const <AppPermission>[],
        );
      _error = null;
      _loading = false;
    });
  }

  Future<void> _open(AppPermission permission) async {
    if (_states[permission] == PermissionState.granted) {
      await explainGrantedPermission(context, permission);
      return;
    }
    // نفس مسار الشرح والطلب بتاع باقي الشاشات: حوار قصير، طلب النظام،
    // ولو بقى مقفول نهائيًا بيطلع زرار «افتح الإعدادات».
    final outcome = await askForPermission(context, permission, service: _service);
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
      case AppPermission.camera:
        return Icons.photo_camera_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('الأذونات'),
      body: DesktopSettingsBody(
        child: _loading
            ? Center(
                child: SizedBox(
                  width: context.sizes.iconMd,
                  height: context.sizes.iconMd,
                  child: CircularProgressIndicator(
                    strokeWidth: context.sizes.borderWidth,
                    color: context.colors.accentGold,
                  ),
                ),
              )
            : SettingsScrollFade(
                child: ListView(
                  padding: EdgeInsets.only(bottom: context.spacing.xxl),
                  children: <Widget>[
                    if (_error != null)
                      _errorStrip(_error!),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.spacing.lg,
                        context.spacing.lg,
                        context.spacing.lg,
                        context.spacing.sm,
                      ),
                      child: Text(
                        'كل إذن بنطلبه في لحظته: الإشعارات بعد أول دخول، '
                        'الميكروفون وقت التسجيل، والصور وقت الإرسال. '
                        'تقدر تقفل أي إذن من إعدادات النظام في أي وقت.',
                        style: context.typography.subtitle
                            .copyWith(color: context.colors.textSecondary),
                      ),
                    ),
                    if (_failedReads.isNotEmpty) _readFailedLine(),
                    for (final permission in _order)
                      _permissionCard(permission),
                    SizedBox(height: context.spacing.md),
                  ],
                ),
              ),
      ),
    );
  }

  /// سطر «القراءة فشلت» — مختلف عن «الإذن مقفول» و«مش معروفة».
  Widget _readFailedLine() {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        bottom: Space.u8,
      ),
      child: Row(
        children: <Widget>[
          Icon(
            Icons.sync_problem_rounded,
            size: Sizes.iconXs,
            color: colors.warning,
          ),
          const SizedBox(width: Space.u8),
          Expanded(
            child: Text(
              'مش قادرين نقرأ حالة بعض الأذونات من النظام — ده مش معناه إنها مقفولة.',
              style: context.typography.caption
                  .copyWith(color: colors.warning),
            ),
          ),
          TextButton(
            onPressed: () => unawaited(_load()),
            style: TextButton.styleFrom(
              // جوه Row: Size.fromHeight عرضه لانهائي وبيكسر التخطيط،
              // فبنحدد العرض والطول بهدف اللمس.
              minimumSize: const Size(
                Sizes.touchTargetMin,
                Sizes.touchTargetMin,
              ),
              foregroundColor: colors.primary,
            ),
            child: const Text('جرّب تاني'),
          ),
        ],
      ),
    );
  }

  /// شريط الخطأ: أوفلاين ليه شريط مختلف، وأي خطأ تاني كارت بزر إعادة.
  Widget _errorStrip(Object error) {
    if (isOfflineError(error)) {
      return OfflineStrip(onRetry: () => unawaited(_load()));
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        top: Space.u12,
      ),
      child: AppEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'مش قادر أقرأ حالة الأذونات',
        description: 'جرّب تاني، أو افتح إعدادات النظام وحدد الإذن من هناك.',
        actionLabel: 'جرّب تاني',
        onAction: () => unawaited(_load()),
        isError: true,
      ),
    );
  }

  Widget _permissionCard(AppPermission permission) {
    final colors = context.colors;
    final state = _states[permission];
    final granted = state == PermissionState.granted;
    final readFailed = _failedReads.contains(permission);
    final known = state != null;
    final accent = readFailed
        ? colors.danger
        : (granted
            ? colors.success
            : (known ? colors.warning : colors.textSecondary));
    final copy = permissionCopy[permission]!;
    return Container(
      margin: const EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        bottom: Space.u12,
      ),
      padding: const EdgeInsets.all(Space.u16),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(Radii.r16),
        border: Border.all(color: accent, width: Sizes.borderWidth),
        boxShadow: context.shadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: Space.u40,
                height: Space.u40,
                decoration: BoxDecoration(
                  color: colors.selectedRowBg,
                  borderRadius: BorderRadius.circular(Radii.r12),
                ),
                child: Icon(
                  _icon(permission),
                  size: context.sizes.iconLg,
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: Space.u12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      copy.title,
                      style: context.typography.chatTitle.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: Space.u4),
                    _stateBadge(
                      accent,
                      readFailed
                          ? 'فشل قراءة الحالة'
                          : permissionStateLabel(state),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.u12),
          Text(
            copy.reason,
            style: context.typography.subtitle
                .copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: Space.u12),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: () => _open(permission),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
                backgroundColor:
                    granted ? colors.accentGoldSubtle : colors.accentGold,
                foregroundColor:
                    granted ? colors.accentGold : colors.onAccentGold,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.r12),
                  side: BorderSide(
                    color: granted ? colors.accentGoldBorder : colors.accentGold,
                    width: Sizes.borderWidth,
                  ),
                ),
              ),
              child: Text(granted ? 'مفتوح — إزاي أقفله' : 'فعّل الإذن'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stateBadge(Color accent, String label) {
    return Container(
      padding: const EdgeInsetsDirectional.only(
        start: Space.u8,
        end: Space.u8,
        top: Space.u2,
        bottom: Space.u2,
      ),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: Opacities.a12),
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: accent, width: Sizes.borderWidth),
      ),
      child: Text(
        label,
        style: context.typography.badge.copyWith(
          color: accent,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
