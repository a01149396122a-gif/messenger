import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../data/auth_service.dart';
import '../../data/chat_repository.dart';
import '../../data/linked_devices_failure.dart';
import '../../domain/models/linked_device.dart';
import '../../data/push_service.dart';
import '../../design/numerals.dart';
import '../../theme/tokens.dart';
import '../../design/widgets/app_empty_state.dart';
import 'settings_widgets.dart';

/// الأجهزة المرتبطة: كل جهاز الحساب مفتوح عليه، مع «ده الجهاز الحالي».
///
/// المصدر `device_tokens` عبر `list_my_devices()` — نفس الصفوف اللي
/// الإشعارات بتتبعت لها، فمفيش نسخة تانية من الحقيقة.
///
/// **حدود لازم تفضل مكتوبة في الشاشة:** الإجراء على جهاز تاني بيوقف
/// إشعاراته بس؛ جلسته بتقفل من «اخرج من الأجهزة التانية» أو لما التوكن
/// بتاعه ينتهي. السبب: إبطال جلسة واحدة محتاج service_role
/// (`supabase/LINKED_DEVICES_V2.md`).
class LinkedDevicesScreen extends StatefulWidget {
  const LinkedDevicesScreen({
    super.key,
    required this.repository,
    this.currentDeviceId,
    this.signOutOthers,
  });

  final ChatRepository repository;

  /// معرّف التنصيب المحلي. الافتراضي من `PushService`، والتست بيحقنه.
  final Future<String?> Function()? currentDeviceId;

  /// خروج من الأجهزة التانية. الافتراضي `AuthService.signOutOthers`،
  /// والتست بيحقنه عشان مايلمسش الشبكة.
  final Future<void> Function()? signOutOthers;

  @override
  State<LinkedDevicesScreen> createState() => _LinkedDevicesScreenState();
}

class _LinkedDevicesScreenState extends State<LinkedDevicesScreen> {
  List<LinkedDevice>? _devices;

  /// فشل جلب الأجهزة — مختلف عن «مفيش أجهزة». طالما مش null، الشاشة بتقول
  /// إنها مش قادرة تجيب الأجهزة وبتدّي «حاول تاني»، مش بتدّعي إن القايمة فاضية.
  LinkedDevicesUnavailable? _error;
  String? _myDeviceId;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final reader = widget.currentDeviceId ?? PushService.currentDeviceId;
    String? mine;
    try {
      mine = await reader();
    } catch (_) {
      mine = null;
    }
    if (mounted) {
      setState(() {
        _myDeviceId = mine;
        // بنعرض السبينر من جديد مع كل محاولة (بما فيها «حاول تاني»).
        _devices = null;
        _error = null;
      });
    }
    try {
      final devices = await widget.repository.listDevices();
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _devices = null;
        _error = error is LinkedDevicesUnavailable
            ? error
            : LinkedDevicesUnavailable(linkedDevicesReasonOf(error),
                cause: error);
      });
    }
  }

  bool _isCurrent(LinkedDevice device) =>
      _myDeviceId != null && device.deviceId == _myDeviceId;

  Future<void> _revoke(LinkedDevice device) async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('توقف إشعارات الجهاز ده؟'),
        content: Text(
          '«${device.displayName}» مش هيوصله إشعارات من حسابك. '
          'الحساب هيفضل مفتوح عليه لحد ما تخرج منه بنفسك أو تستخدم '
          '«اخرج من الأجهزة التانية».',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'وقف الإشعارات',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.repository.revokeDevice(device.deviceId);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text('اتوقفت إشعارات «${device.displayName}»'),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('مقدرتش أوقف الإشعارات — جرّب تاني'),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOutOthers() async {
    final bool? ok = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: const Text('تخرج من الأجهزة التانية؟'),
        content: const Text(
          'كل جهاز تاني هيتقفل ومش هيقدر يفتح من غير كلمة السر. '
          'الجهاز اللي في إيدك هيفضل مفتوح.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          destructiveTextButton(
            dialogContext,
            label: 'خروج',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      if (widget.signOutOthers != null) {
        await widget.signOutOthers!();
      } else {
        await AuthService().signOutOthers();
      }
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('خرجت من الأجهزة التانية'),
      ));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('مقدرتش أخرج من الأجهزة التانية — جرّب تاني'),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final devices = _devices;
    final others = (devices ?? const <LinkedDevice>[])
        .where((LinkedDevice d) => !_isCurrent(d))
        .length;
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: SettingsAppBar(
        'الأجهزة المرتبطة',
        actions: <Widget>[
          IconButton(
            tooltip: 'تحديث',
            onPressed: _busy ? null : () => unawaited(_load()),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: DesktopSettingsBody(
        child: _error != null
            ? AppEmptyState(
                isError: true,
                icon: Icons.cloud_off_rounded,
                title: 'مش قادر أجيب الأجهزة',
                description: _error!.arabicReason,
                actionLabel: 'حاول تاني',
                onAction: () => unawaited(_load()),
              )
            : devices == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: <Widget>[
                  if (others > 0)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                          Space.u16, Space.u12, Space.u16, Space.u4),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _busy ? null : _signOutOthers,
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('اخرج من الأجهزة التانية'),
                        ),
                      ),
                    ),
                  Expanded(
                    child: devices.isEmpty
                        ? const AppEmptyState(
                            icon: Icons.devices_other_rounded,
                            title: 'مفيش أجهزة مسجّلة',
                            description: kIsWeb
                                // الويب مش بيسجّل جهاز (مفيش FCM للويب) —
                                // السطر بيقول كده بدل ما يخلّي المستخدم
                                // يستنى تسجيل عمره ما هيجي.
                                ? 'الأجهزة المرتبطة بيسجّل الموبايل بس.'
                                : 'الجهاز ده هيتسجل أول ما الإشعارات '
                                    'تشتغل. لو لسه فاضي، اسحب لتحديث.',
                          )
                        : ListView.separated(
                            itemCount: devices.length,
                            separatorBuilder: (_, __) =>
                                const Divider(height: 1),
                            itemBuilder: (BuildContext context, int index) {
                              final device = devices[index];
                              final current = _isCurrent(device);
                              return _DeviceRow(
                                device: device,
                                current: current,
                                onRevoke: current || _busy
                                    ? null
                                    : () => _revoke(device),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// صف جهاز: أيقونة، الاسم، آخر نشاط، وشارة «ده الجهاز الحالي».
class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.device,
    required this.current,
    required this.onRevoke,
  });

  final LinkedDevice device;
  final bool current;
  final VoidCallback? onRevoke;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListTile(
      leading: Icon(
        device.platform.toLowerCase() == 'web'
            ? Icons.language_rounded
            : Icons.smartphone_rounded,
        color: colors.textSecondary,
      ),
      title: Row(
        children: <Widget>[
          Flexible(
            child: Text(
              device.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.titleMedium,
            ),
          ),
          if (current) ...<Widget>[
            const SizedBox(width: Space.u8),
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u8, Space.u2, Space.u8, Space.u2),
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: Opacities.a16),
                borderRadius: BorderRadius.circular(Radii.r8),
              ),
              child: Text(
                'ده الجهاز الحالي',
                style: context.texts.labelSmall?.copyWith(color: colors.primary),
              ),
            ),
          ],
        ],
      ),
      subtitle: Text(
        _lastActiveLabel(device),
        style: context.texts.bodySmall?.copyWith(color: colors.textSecondary),
      ),
      trailing: current || onRevoke == null
          ? null
          : IconButton(
              tooltip: 'وقف الإشعارات',
              onPressed: onRevoke,
              icon: const Icon(Icons.notifications_off_outlined),
            ),
    );
  }

  /// آخر نشاط بصيغة عربية-هندية زي باقي التطبيق.
  static String _lastActiveLabel(LinkedDevice device) {
    final at = device.lastActiveAt;
    if (at == null) return 'آخر نشاط: غير معروف';
    final diff = DateTime.now().difference(at);
    if (diff.inMinutes < 2) return 'آخر نشاط: دلوقتي';
    if (diff.inHours < 1) return 'آخر نشاط: من ${_ar(diff.inMinutes)} دقيقة';
    if (diff.inHours < 24) return 'آخر نشاط: من ${_ar(diff.inHours)} ساعة';
    if (diff.inDays < 30) return 'آخر نشاط: من ${_ar(diff.inDays)} يوم';
    final local = at;
    return 'آخر نشاط: ${Ar.number(local.day)}/${Ar.number(local.month)}/${Ar.number(local.year)}';
  }

  static String _ar(int n) =>
      n.toString().replaceAllMapped(RegExp('[0-9]'), (Match m) {
        const digits = '٠١٢٣٤٥٦٧٨٩';
        return digits[int.parse(m[0]!)];
      });
}
