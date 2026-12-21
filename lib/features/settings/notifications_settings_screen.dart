import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_settings.dart';
import '../../data/push_diagnostics.dart';
import '../../data/self_setup_channel.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';
import '../../design/app_icons.dart';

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

  @override
  void initState() {
    super.initState();
    AppSettings.instance.load();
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
    return Scaffold(
      appBar: const SettingsAppBar('الإشعارات'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(child: ListView(
        padding: EdgeInsets.only(bottom: context.spacing.xxl),
        children: <Widget>[
          const SettingsSectionLabel('الرسايل'),
          SettingsCard(
            children: <Widget>[
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.notificationSound,
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: AppIcons.volumeUp,
                  title: 'النغمة',
                  subtitle: 'صوت لما توصلك رسالة',
                  value: value,
                  onChanged: (next) =>
                      AppSettings.instance.setNotificationSound(next),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.notificationVibrate,
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: AppIcons.vibration,
                  title: 'الاهتزاز',
                  subtitle: 'اهتزاز مع الإشعار',
                  value: value,
                  onChanged: (next) =>
                      AppSettings.instance.setNotificationVibrate(next),
                ),
              ),
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.notificationPreview,
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: AppIcons.visibilityOutlined,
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
          const SettingsSectionLabel('مش بتوصلك إشعارات؟'),
          SettingsCard(children: [
            SettingsTile(
                icon: AppIcons.batterySaverOutlined,
                title: 'مش بتوصلك إشعارات؟',
                subtitle: 'خلّي النظام ما يقفلش التطبيق في الخلفية',
                onTap: _openBatteryExemption),
          ]),
          const SettingsSectionLabel('قياس التأخير'),
          SettingsCard(children: <Widget>[
            ValueListenableBuilder<bool>(
              valueListenable: AppSettings.instance.pushDiagnostics,
              builder: (context, value, _) => SettingsSwitchTile(
                icon: AppIcons.speedOutlined,
                title: 'قياس تأخير الإشعارات',
                subtitle: value
                    ? 'بيسجّل فرق الوقت بين إرسال السيرفر ووصول الإشعار'
                    : 'مقفول — مفيش أي قياس',
                value: value,
                onChanged: (next) =>
                    AppSettings.instance.setPushDiagnostics(next),
              ),
            ),
            ValueListenableBuilder<int?>(
              valueListenable: PushDiagnostics.instance.lastGapMs,
              builder: (context, gap, _) => SettingsTile(
                icon: AppIcons.timerOutlined,
                title: 'آخر إشعار',
                subtitle: gap == null
                    ? 'مفيش قياس لسه'
                    : 'التأخير: ${PushDiagnostics.describe(gap)}',
                onTap: () => PushDiagnostics.instance.loadLast(),
              ),
            ),
          ]),
          const SettingsSectionLabel('التطبيق مقفول'),
          SettingsCard(children: [
            SettingsTile(
                icon: AppIcons.profileSettings,
                title: 'إشعارات النظام',
                subtitle: _systemSettingsHint(context),
                onTap: _openSystemSettings)
          ]),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.spacing.xl,
              context.spacing.lg,
              context.spacing.xl,
              0,
            ),
            child: Text(
              'مفاتيح النغمة والاهتزاز والمعاينة للإشعارات اللي بيعرضها التطبيق وهو شغّال. لما يكون مقفول، الإشعار بيظهر من غير نص الرسالة.',
              style: context.texts.bodySmall,
            ),
          ),
        ],
      )),
      ),
    );
  }
}
