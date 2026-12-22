import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/permission_service.dart';
import '../../theme/design_tokens.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';

/// «الإشعارات مش بتوصل»: خطوات إصلاح الإشعارات في الخلفية.
///
/// ليه شاشة لوحدها؟ أندرويد بيوقف التطبيق في الخلفية بعد شوية، وكل شركة
/// بتحط القيود بتاعتها في مكان مختلف. على شاومي (MIUI) فيه **تلات** حاجات
/// لازم المستخدم يعملها بنفسه — إعفاء البطارية، التشغيل التلقائي، وقفل
/// التطبيق في شاشة التطبيقات الأخيرة — وكل واحدة في إعدادات مختلفة. شريط
/// واحد «خلّي رسايل تشتغل في الخلفية» كان بيعمل أول واحدة بس، والباقي
/// المستخدم مش عارفه.
///
/// الشاشة بتشتغل على أي أندرويد (الخطوات العامة)، وبتزوّد خطوات شاومي
/// لما الجهاز يكون شاومي/ريد مي/بوكو.
class NotificationsTroubleshootScreen extends StatefulWidget {
  const NotificationsTroubleshootScreen({super.key, this.service});

  final PermissionService? service;

  @override
  State<NotificationsTroubleshootScreen> createState() =>
      _NotificationsTroubleshootScreenState();
}

class _NotificationsTroubleshootScreenState
    extends State<NotificationsTroubleshootScreen>
    with WidgetsBindingObserver {
  PermissionService get _service => widget.service ?? PermissionService.instance;

  /// نوع الجهاز: منه بنعرف نعرض خطوات شاومي ولا لأ.
  DeviceVendor _vendor = DeviceVendor.unknown;
  /// null = مش عارفين (قراءة فشلت أو المنصة مش بتدعم السؤال).
  bool? _ignoringBattery;
  PermissionState? _permission;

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
    // رجوع من إعدادات النظام: الحالة اللي معروضة بقت قديمة (المستخدم
    // ممكن يكون فعّل استثناء البطارية أو الإشعارات من هناك).
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  /// رقم التحميل الحالي: تحميل جديد بيلغي اللي قبله، فالرجوع من الإعدادات
  /// بسرعة مرتين ما يكتبش حالة قديمة فوق الجديدة.
  int _loadGeneration = 0;

  Future<void> _load() async {
    final int generation = ++_loadGeneration;
    final vendor = await _service.deviceVendor();
    final ignoring = await _service.isIgnoringBatteryOptimizations();
    final permission =
        await _service.status(AppPermission.notifications);
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _vendor = vendor;
      _ignoringBattery = ignoring;
      _permission = permission;
    });
  }

  Future<void> _requestBatteryExemption() async {
    await _service.requestIgnoreBatteryOptimizations();
    // المستخدم ممكن يرجع من غير ما يعمل حاجة — بنقرا الحالة الحقيقية.
    await _load();
  }

  Future<void> _openAutostart() async {
    final opened = await _service.openAutostartSettings();
    if (!mounted) return;
    if (!opened) {
      // بعض إصدارات MIUI مبتردّش على النية دي: بنقول للمستخدم الفتح اليدوي
      // بدل ما الزرار يبان ميّت.
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('افتح الإعدادات ← التطبيقات ← إدارة التطبيقات ← رسايل'),
      ));
    }
  }

  Future<void> _openNotificationSettings() async {
    await _service.openSettings(notifications: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final xiaomi = _vendor.isXiaomi;
    final granted = _permission == PermissionState.granted;
    return Scaffold(
      appBar: const SettingsAppBar('الإشعارات مش بتوصل'),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.u24),
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u24,
                  Space.u16,
                  Space.u24,
                  Space.u8,
                ),
                child: Text(
                  xiaomi
                      ? 'شاومي بتقفل التطبيقات اللي مش شغالة عشان توفّر البطارية، '
                          'فالرسايل بتتأخر لحد ما تفتح التطبيق. اعمل الخطوات دي مرة واحدة.'
                      : 'أندرويد بيوقف التطبيقات اللي مش شغالة عشان توفّر البطارية، '
                          'فالرسايل بتتأخر لحد ما تفتح التطبيق. اعمل الخطوات دي مرة واحدة.',
                  style: context.texts.bodySmall?.copyWith(
                    color: c.textSecondary,
                  ),
                ),
              ),
              if (xiaomi) const SettingsKitLabel('خطوات شاومي (MIUI)')
              else const SettingsKitLabel('الإشعارات في الخلفية'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: Icons.battery_saver_outlined,
                    title: xiaomi ? '١. إعفاء البطارية' : 'إعفاء البطارية',
                    subtitle: xiaomi
                        ? 'البطارية ← بدون قيود، أو دوس هنا ووافق على الحوار'
                        : 'دوس هنا ووافق على حوار النظام',
                    // null = مش عارفين: بنقولها بالنص بدل ما تبان زي
                    // «مش مستثنى».
                    value: _ignoringBattery == null
                        ? 'مش معروف'
                        : (_ignoringBattery! ? 'مفعّل' : 'مش مفعّل'),
                    iconColor: _ignoringBattery == true ? c.success : null,
                    onTap: _requestBatteryExemption,
                    showChevron: false,
                  ),
                  if (xiaomi)
                    SettingsKitTile(
                      icon: Icons.rocket_launch_outlined,
                      title: '٢. التشغيل التلقائي',
                      subtitle:
                          'إعدادات ← التطبيقات ← إدارة التطبيقات ← رسايل ← '
                          'التشغيل التلقائي: شغّله',
                      onTap: _openAutostart,
                    ),
                  if (xiaomi)
                    const SettingsKitTile(
                      icon: Icons.lock_outline,
                      title: '٣. اقفل التطبيق',
                      subtitle:
                          'افتح شاشة التطبيقات الأخيرة واسحب رسايل لتحت (أيقونة '
                          'القفل) — كده شاومي مش هتقفله',
                      showChevron: false,
                    ),
                ],
              ),
              const SettingsKitLabel('إذن النظام'),
              SettingsKitCard(
                children: <Widget>[
                  SettingsKitTile(
                    icon: granted
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_off_outlined,
                    title: 'إشعارات النظام',
                    subtitle: 'لازم تكون مفعّلة عشان أي إشعار يظهر',
                    value: _permission == null ? null : (granted ? 'مفعّل' : 'مقفول'),
                    titleColor: granted ? null : c.warning,
                    iconColor: granted ? c.success : c.warning,
                    onTap: _openNotificationSettings,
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
                  'بعد الخطوات دي، جرّب تقفل التطبيق خالص وتخلّي حد يبعتلك رسالة — '
                  'الإشعار لازم ييجي في ثواني.',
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
