import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_settings.dart';
import '../../data/permission_service.dart';
import '../../data/self_setup_channel.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';
import '../../theme/design_tokens.dart';

/// الإشعارات: نغمة، اهتزاز، معاينة.
///
/// دي إعدادات الجهاز، بتتحفظ محليًا ([AppSettings]) و`NotificationService`
/// بيقراها وقت عرض الإشعار — مش وقت الضغط على المفتاح.
class NotificationsSettingsScreen extends StatefulWidget {
  const NotificationsSettingsScreen({super.key});

  @override
  State<NotificationsSettingsScreen> createState() =>
      _NotificationsSettingsScreenState();
}

class _NotificationsSettingsScreenState
    extends State<NotificationsSettingsScreen> {

  /// نسخة الويب مالهاش «أندرويد» — النص بيتغيّر حسب المنصة.
  String _systemSettingsHint(BuildContext context) {
    if (kIsWeb) return 'تحكّم في الصوت والاهتزاز من إعدادات المتصفح';
    switch (Theme.of(context).platform) {
      case TargetPlatform.android:
        return 'تحكّم في الصوت والاهتزاز من أندرويد';
      case TargetPlatform.iOS:
        return 'تحكّم في الصوت والاهتزاز من إعدادات الآيفون';
      default:
        return 'تحكّم في الصوت والاهتزاز من إعدادات النظام';
    }
  }

  /// حالة إذن الإشعارات من النظام: بتحكم في الصف اللي فوق.
  PermissionState? _permission;

  @override
  void initState() {
    super.initState();
    AppSettings.instance.load();
    unawaited(_loadPermission());
  }

  Future<void> _loadPermission() async {
    PermissionState? state;
    try {
      state =
          await PermissionService.instance.status(AppPermission.notifications);
    } catch (_) {
      // منصة مش مدعومة: الحالة تفضل «مش معروفة» والصف ما يبانش كتحذير.
      state = null;
    }
    if (mounted) setState(() => _permission = state);
  }

  Future<void> _openSystemSettings() async {
    try {
      await const MethodChannel('messenger/permissions')
          .invokeMethod<bool>('openNotificationSettings');
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('افتح إشعارات رسايل من إعدادات الجهاز.')));
    }
    if (mounted) await _loadPermission();
  }

  /// البند الوحيد اللي المستخدم بيدوسه بنفسه: بيفتح حوار النظام بتاع
  /// إعفاء البطارية على طول. مفيش أي طلب تلقائي، ومفيش أي كارت في التطبيق.
  Future<void> _openBatteryExemption() async {
    final opened = await SelfSetupChannel.requestIgnoreBatteryOptimizations();
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('افتح إعدادات البطارية من إعدادات الجهاز.')));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final permission = _permission;
    final known = permission != null;
    final granted = permission == PermissionState.granted;
    // «مقفول» بتحذير بس لما نكون عارفين الحالة فعلًا؛ لو لسه بنقراها
    // أو المنصة مش مدعومة، الصف يفضل محايد بدل ما يقلق المستخدم بلا سبب.
    final warn = known && !granted;
    return Scaffold(
      appBar: const SettingsAppBar('الإشعارات'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.u24),
            children: <Widget>[
              const SettingsKitLabel('الرسايل'),
              SettingsKitCard(
                children: <Widget>[
                  ValueListenableBuilder<bool>(
                    valueListenable: AppSettings.instance.notificationSound,
                    builder: (context, value, _) => SettingsKitSwitch(
                      icon: Icons.volume_up_outlined,
                      title: 'النغمة',
                      subtitle: 'صوت لما توصلك رسالة',
                      value: value,
                      onChanged: (next) =>
                          AppSettings.instance.setNotificationSound(next),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: AppSettings.instance.notificationVibrate,
                    builder: (context, value, _) => SettingsKitSwitch(
                      icon: Icons.vibration,
                      title: 'الاهتزاز',
                      subtitle: 'اهتزاز مع الإشعار',
                      value: value,
                      onChanged: (next) =>
                          AppSettings.instance.setNotificationVibrate(next),
                    ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: AppSettings.instance.notificationPreview,
                    builder: (context, value, _) => SettingsKitSwitch(
                      icon: Icons.visibility_outlined,
                      title: 'نص الرسالة في الإشعار',
                      subtitle: value
                          ? 'اسم المرسل والنص — والنص بيبان والتطبيق مفتوح بس'
                          : 'اسم المرسل بس، والنص مخفي لحد ما تفتح التطبيق',
                      value: value,
                      onChanged: (next) =>
                          AppSettings.instance.setNotificationPreview(next),
                    ),
                  ),
                ],
              ),
              const SettingsKitLabel('الإشعارات في الخلفية'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: Icons.battery_saver_outlined,
                    title: 'مش بتوصلك إشعارات؟',
                    subtitle: 'خلّي النظام ما يقفلش التطبيق في الخلفية',
                    onTap: _openBatteryExemption,
                  ),
                ],
              ),
              const SettingsKitLabel('إذن النظام'),
              SettingsKitCard(
                children: <Widget>[
                  // حالة الإذن بتتقال بالكلام واللون مع بعض: أخضر لما مفعّل،
                  // تحذيري لما مقفول، ومعاه زرار إصلاح بيفتح إعدادات النظام.
                  SettingsKitTile(
                    icon: granted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    title: 'إشعارات النظام',
                    subtitle: _systemSettingsHint(context),
                    value: permission == null
                        ? null
                        : (granted ? 'مفعّل' : 'مقفول'),
                    titleColor: warn ? c.warning : null,
                    iconColor: granted
                        ? c.success
                        : (warn ? c.warning : c.textSecondary),
                    onTap: _openSystemSettings,
                    showChevron: false,
                  ),
                  if (warn)
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(
                        Space.u16,
                        Space.u0,
                        Space.u16,
                        Space.u12,
                      ),
                      child: SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: _openSystemSettings,
                          icon: Icon(
                            Icons.settings_outlined,
                            size: Sizes.iconSm,
                          ),
                          label: const Text('افتح إعدادات الإشعارات'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(Space.u48),
                            foregroundColor: c.warning,
                            side: BorderSide(color: c.warning),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(Radii.r12),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u24,
                  Space.u16,
                  Space.u24,
                  0,
                ),
                child: Text(
                  'مفاتيح النغمة والاهتزاز والمعاينة للإشعارات اللي بيعرضها التطبيق وهو شغّال. لما يكون مقفول، الإشعار بيظهر من غير نص الرسالة.',
                  style: context.texts.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
