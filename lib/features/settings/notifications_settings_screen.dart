import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/settings/notification_alerts.dart';
import '../../data/app_settings.dart';
import '../../data/notification_service.dart';
import '../../data/permission_service.dart';
import 'notifications_troubleshoot_screen.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';
import '../../theme/tokens.dart';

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
    final state =
        await PermissionService.instance.status(AppPermission.notifications);
    if (mounted) setState(() => _permission = state);
  }

  Future<void> _openSystemSettings() async {
    try {
      await const MethodChannel('messenger/permissions')
          .invokeMethod<bool>('openNotificationSettings');
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('افتح إشعارات Kokly من إعدادات الجهاز.')));
    }
    if (mounted) await _loadPermission();
  }

  /// شاشة الإصلاح: فيها خطوات شاومي وإعفاء البطارية في مكان واحد.
  /// الخطوة الأولى جوّاها هي نفس حوار النظام (دوسة واحدة)، فمفيش حاجة
  /// اتشالت من هنا — بس المستخدم بقى شايف باقي خطوات MIUI كمان.
  Future<void> _openTroubleshoot() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => const NotificationsTroubleshootScreen(),
      ),
    );
    if (mounted) await _loadPermission();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final permission = _permission;
    final granted = permission == PermissionState.granted;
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
              const SettingsKitLabel('شكل كل نوع'),
              SettingsKitCard(
                children: <Widget>[
                  for (final NotificationKind kind in NotificationKind.values)
                    ValueListenableBuilder<NotificationAlert>(
                      valueListenable: NotificationAlertStore.instance.of(kind),
                      builder: (context, alert, _) => SettingsKitTile(
                        icon: _kindIcon(kind),
                        title: _kindLabel(kind),
                        subtitle: alert.label,
                        onTap: () => _pickAlert(kind, alert),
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
                    subtitle: 'خطوات إصلاح الإشعارات في الخلفية (وشاومي)',
                    onTap: _openTroubleshoot,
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
                    titleColor: granted ? null : c.warning,
                    iconColor: granted ? c.success : c.warning,
                    onTap: _openSystemSettings,
                    showChevron: false,
                  ),
                  if (permission != null && !granted)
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

  /// اختيار شكل الإشعار لنوع، ثم معاينة فورية بنفس الشكل.
  Future<void> _pickAlert(NotificationKind kind, NotificationAlert current) async {
    final NotificationAlert? picked = await showModalBottomSheet<NotificationAlert>(
      context: context,
      showDragHandle: true,
      // الشيت ده كان بيفتح بخلفية شفافة: سطور الشاشة اللي تحته كانت
      // بتتداخل مع نص الشيت. باقي شيتات التطبيق بتعدي على `showAppSheet`
      // اللي بيحط سطح صريح، وده الوحيد اللي بينادي `showModalBottomSheet`
      // على طول.
      backgroundColor: context.colors.card.withValues(alpha: 1),
      // وضوح الخلفية مش مضمون من الثيم لوحده: الثيم بيحط
      // `modalBackgroundColor`، ولو أي طبقة تلوين/شفافية عدّت من الثيم
      // الشيت بيبان شفاف. سطح صريح هنا بيقفل الباب ده.
      // وعلى الشاشات العريضة الشيت كان بيفرد على العرض كله؛ بنحصوره
      // في عمود مقروء زي باقي الشيتات.
      constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.r16)),
      ),
      // أربع صفوف بعنوان وشرح: من غير سكرول وبحد أقصى للارتفاع، آخر صف كان
      // بيتقطع على الشاشات القصيرة أو مع تكبير الخط.
      isScrollControlled: true,
      // سطح معتم صريح **جوه** الشيت كمان، مش بس `backgroundColor` بتاع
      // النداء: اللي اتقاس على 222 إن صفوف الصفحة اللي تحت الشيت لسه
      // باينة من وراه (أيقونات وشيفرونات). الحاجز اللي بيضمن ده إن
      // المحتوى نفسه بيترسم على `Material` معتم، مهما كان الثيم أو
      // إعدادات الشيت.
      builder: (sheetContext) => Material(
        type: MaterialType.canvas,
        // `card` مش `surface`: الاتنين معتمين، بس `surface` هنا **هو
        // لون خلفية الشاشة بالظبط** (11,16,20)، فالشيت بيبقى بلا سطح
        // ظاهر أصلًا حتى وهو معتم ١٠٠٪. الكروت في التطبيق بترسم بـ`card`
        // (31,39,42)، والشيت المفروض يبان كسطح فوق الصفحة.
        // و`alpha: 1` صريحة عشان أي شفافية جاية من الباليت ما ترجعش.
        color: context.colors.card.withValues(alpha: 1),
        child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.8,
          ),
          // السكرول جوه الشيت: المحتوى أربع صفوف بعنوان وشرح، ومع تكبير
          // الخط أو شاشة قصيرة آخر صف كان بيتقطع.
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final NotificationAlert option in NotificationAlert.values)
                  Semantics(
                    selected: option == current,
                    inMutuallyExclusiveGroup: true,
                    child: ListTile(
                      leading: Icon(
                        option == current
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      title: Text(option.label),
                      subtitle: Text(option.description),
                      onTap: () => Navigator.of(sheetContext).pop(option),
                    ),
                  ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
    if (picked == null || picked == current) return;
    await NotificationAlertStore.instance.set(kind, picked);
    // المعاينة الفورية: نفس المسار الحقيقي بنفس شكل التنبيه.
    unawaited(NotificationService.instance.previewAlert(kind));
  }
}

String _kindLabel(NotificationKind kind) => switch (kind) {
      NotificationKind.message => 'الرسايل',
      NotificationKind.group => 'المجموعات',
      NotificationKind.call => 'المكالمات',
      NotificationKind.status => 'الحالات',
    };

IconData _kindIcon(NotificationKind kind) => switch (kind) {
      NotificationKind.message => Icons.chat_bubble_outline,
      NotificationKind.group => Icons.groups_outlined,
      NotificationKind.call => Icons.call_outlined,
      NotificationKind.status => Icons.trip_origin,
    };
