import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/app_settings.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الإشعارات')),
      body: ListView(
        padding: EdgeInsets.only(bottom: context.tokens.spacing.xxxl),
        children: <Widget>[
          const SettingsSectionLabel('الرسايل'),
          SettingsCard(
            children: <Widget>[
              ValueListenableBuilder<bool>(
                valueListenable: AppSettings.instance.notificationSound,
                builder: (context, value, _) => SettingsSwitchTile(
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
                builder: (context, value, _) => SettingsSwitchTile(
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
                builder: (context, value, _) => SettingsSwitchTile(
                  icon: Icons.visibility_outlined,
                  title: 'معاينة الرسالة',
                  subtitle: value
                      ? 'نص الرسالة بيبان في الإشعار'
                      : 'بيبان "رسالة جديدة" بس — أأمن لو حد شايف شاشتك',
                  value: value,
                  onChanged: (next) =>
                      AppSettings.instance.setNotificationPreview(next),
                ),
              ),
            ],
          ),
          const SettingsSectionLabel('التطبيق مقفول'),
          SettingsCard(children: [
            SettingsTile(
                icon: Icons.settings_outlined,
                title: 'إشعارات النظام',
                subtitle: 'تحكّم في الصوت والاهتزاز من أندرويد',
                onTap: _openSystemSettings)
          ]),
          Padding(
            padding: EdgeInsetsDirectional.fromSTEB(
              context.tokens.spacing.xl,
              context.tokens.spacing.lg,
              context.tokens.spacing.xl,
              0,
            ),
            child: Text(
              'مفاتيح النغمة والاهتزاز والمعاينة للإشعارات اللي بيعرضها التطبيق وهو شغّال. لما يكون مقفول، الإشعار بيظهر من غير نص الرسالة.',
              style: context.texts.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
