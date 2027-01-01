import 'package:flutter/material.dart';

import '../../core/settings/app_settings_store.dart';
import '../../data/app_settings.dart';
import '../../theme/app_theme.dart';
import 'settings_kit.dart';
import 'settings_widgets.dart';

/// الوصول: كل اللي بيخلي التطبيق أسهل في القراءة والاستخدام.
///
/// كل صف هنا حقيقي: حجم النص بيغيّر `AppSettings.textScale` (نفس اللي
/// شاشة المحادثات بتستخدمه، فالتغيير هنا بيبان هناك والعكس)، وتقليل
/// الحركة بيقفل مدد ومنحنيات التطبيق من `AppSettingsStore`.
///
/// مفيش صف «قريبًا»: اللي مش موجود عندنا (زي تباين ألوان أعلى أو نص عريض
/// على مستوى النظام) مش بيظهر هنا خالص.
class AccessibilitySettingsScreen extends StatelessWidget {
  const AccessibilitySettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('الوصول', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
            child: ListView(
              padding: const EdgeInsetsDirectional.only(bottom: Space.u24),
              children: <Widget>[
                const SettingsKitLabel('حجم نص الرسايل'),
                ValueListenableBuilder<double>(
                  valueListenable: AppSettings.instance.textScale,
                  builder: (BuildContext context, double scale, _) =>
                      SettingsKitCard(
                    children: <Widget>[
                      for (final double option in AppSettings.textScaleOptions)
                        SettingsKitRadio<double>(
                          value: option,
                          groupValue: scale,
                          title: AppSettings.textScaleLabel(option),
                          subtitle: option == 1.0 ? 'الحجم الافتراضي' : null,
                          onSelected: (double value) =>
                              AppSettings.instance.setTextScale(value),
                        ),
                    ],
                  ),
                ),
                const SettingsKitLabel('الحركة'),
                ValueListenableBuilder<bool>(
                  valueListenable: AppSettingsStore.instance.reduceMotion,
                  builder: (BuildContext context, bool reduce, _) =>
                      SettingsKitCard(
                    children: <Widget>[
                      SettingsKitSwitch(
                        icon: Icons.motion_photos_off_outlined,
                        title: 'تقليل الحركة',
                        subtitle: 'بيقلل الأنيميشن في كل الشاشات',
                        value: reduce,
                        onChanged: (bool value) =>
                            AppSettingsStore.instance.setReduceMotion(value),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u24,
                    Space.u16,
                    Space.u24,
                    0,
                  ),
                  child: Text(
                    'حجم النص بيأثر على الرسايل والقوايم في كل التطبيق، '
                    'وتقليل الحركة بيوقف الانتقالات الطويلة والحركات المتكررة.',
                    style: context.texts.bodySmall?.copyWith(
                      color: context.colors.textSecondary,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
