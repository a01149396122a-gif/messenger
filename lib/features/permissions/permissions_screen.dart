import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/offline_error.dart';
import '../../data/permission_service.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/offline_retry_bar.dart';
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

  /// رقم التحميل الحالي: أي تحميل جديد بيلغي اللي قبله، فاستدعاءان
  /// متداخلان (initState + رجوع من الخلفية) ما يكتبوش حالة قديمة فوق
  /// الجديدة لو خلص الأقدم بعد الأحدث.
  int _loadGeneration = 0;

  Future<void> _load() async {
    final int generation = ++_loadGeneration;
    final states = <AppPermission, PermissionState?>{};
    try {
      for (final permission in _order) {
        states[permission] = await _service.refresh(permission);
      }
    } catch (error) {
      // الحالة مش معروفة: بنقول للمستخدم بدل ما نسيب الشاشة على «بتحمّل»
      // للأبد، وبنحفظ الحالات اللي قُرأت فعلًا.
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _states.addAll(states);
        _error = error;
        _loading = false;
      });
      return;
    }
    final supported = await _service.supported;
    if (!mounted || generation != _loadGeneration) return;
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
      // مفعّل: الضغط بيفتح إعدادات النظام على طول، من غير حوار شرح.
      await _service.openSettings(
        notifications: permission == AppPermission.notifications,
      );
      return;
    }
    // نفس مسار الشرح والطلب بتاع باقي الشاشات: حوار قصير، طلب النظام،
    // ولو بقى مقفول نهائيًا بيطلع زرار «افتح الإعدادات».
    final outcome = await askForPermission(context, permission, service: _service);
    if (!mounted) return;
    // بنعيد التحميل دايمًا: الإذن ممكن يتحوّل من denied لـblocked (أو
    // العكس) من غير ما النتيجة تبقى granted، والسطر لازم يعكس الحالة
    // الجديدة بدل ما يفضل على كلام قديم.
    if (outcome != PermissionOutcome.unsupported) await _load();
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
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.u16,
                        Space.u16,
                        Space.u16,
                        Space.u12,
                      ),
                      child: Text(
                        'كل إذن بنطلبه في لحظته، وتقدر تقفله من إعدادات النظام.',
                        style: context.typography.subtitle
                            .copyWith(color: context.colors.textSecondary),
                      ),
                    ),
                    if (_failedReads.isNotEmpty) _readFailedLine(),
                    _permissionsCard(),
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
      return OfflineRetryBar(onRetry: () => unawaited(_load()));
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

  /// كارت واحد هادي مجمّع لكل الأذونات: صف لكل إذن وفاصل رفيع بينهم.
  ///
  /// بدل أربع كروت بحدود صفراء/خضراء صارخة: الحالة بتتقري من سطر صغير
  /// جانب العنوان، والإطار لون واحد محايد.
  Widget _permissionsCard() {
    final colors = context.colors;
    final rows = <Widget>[];
    for (var i = 0; i < _order.length; i++) {
      if (i > 0) {
        rows.add(
          Divider(
            height: Sizes.dividerThickness,
            thickness: Sizes.dividerThickness,
            indent: Space.u16 + Space.u40 + Space.u12,
            endIndent: Space.u16,
            color: colors.border,
          ),
        );
      }
      rows.add(_permissionRow(_order[i]));
    }
    return Container(
      margin: const EdgeInsetsDirectional.only(
        start: Space.u16,
        end: Space.u16,
        bottom: Space.u4,
      ),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(Radii.r16),
        border: Border.all(color: colors.border, width: Sizes.borderWidth),
        boxShadow: context.shadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: rows),
    );
  }

  Widget _permissionRow(AppPermission permission) {
    final colors = context.colors;
    final state = _states[permission];
    final granted = state == PermissionState.granted;
    final readFailed = _failedReads.contains(permission);
    final copy = permissionCopy[permission]!;
    // الذهبي لحالة واحدة بس: الإشعارات وهي مقفولة — هي الوحيدة اللي
    // بتوقف وصول الرسايل فعلًا. باقي الصفوف محايدة.
    // فشل القراءة مش «مقفول»: من غير استثنائه كان بيتلوّن ذهبي وبعدين
    // النص بيتحطّ عليه بلون التحذير — تباين مش مقروء.
    final highlighted =
        permission == AppPermission.notifications && !granted && !readFailed;
    // فشل قراءة الحالة تحذير مش خطأ: «danger» محجوز للأفعال اللي بتضر
    // (زي تأكيد الحذف الجماعي)، والشريط فوق كمان بيستخدم warning.
    final statusColor = readFailed
        ? colors.warning
        : (granted
            ? colors.success
            : (highlighted ? colors.accentGold : colors.textSecondary));
    final statusLabel = readFailed
        ? 'مش قادرين نقرأ الحالة'
        : (granted ? '✓ مفعّل' : permissionStateLabel(state));

    return InkWell(
      onTap: () => unawaited(_open(permission)),
      child: Container(
        color: highlighted ? colors.accentGoldSubtle : null,
        padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u12,
          Space.u12,
          Space.u12,
        ),
        child: Row(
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
                size: Sizes.iconMd,
                color: granted
                    ? colors.textSecondary
                    : (highlighted ? colors.accentGold : colors.textPrimary),
              ),
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    copy.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.chatTitle.copyWith(
                      color: colors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: Space.u2),
                  Text(
                    statusLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        context.typography.badge.copyWith(color: statusColor),
                  ),
                ],
              ),
            ),
            // المقفول: نص + سهم بس — من غير زرار ذهبي في كل صف.
            if (!granted)
              Icon(
                Icons.chevron_right,
                size: Sizes.iconMd,
                color: highlighted ? colors.accentGold : colors.textSecondary,
                textDirection: TextDirection.rtl,
              ),
          ],
        ),
      ),
    );
  }
}
