import 'package:flutter/material.dart';

import '../../data/theme_mode_service.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';

/// المظهر: داكن (الافتراضي) / فاتح / حسب النظام.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const SettingsAppBar('المظهر', divider: true),
      body: DesktopSettingsBody(
        child: SettingsScrollFade(child: ValueListenableBuilder<ThemeMode>(
        valueListenable: ThemeModeService.instance.mode,
        builder: (context, mode, _) => ListView(
          padding: const EdgeInsetsDirectional.symmetric(
          horizontal: Space.u16,
          vertical: Space.u12,
        ),
          children: <Widget>[
            const SettingsSectionLabel('ألوان التطبيق'),
            SettingsCard(
              children: <Widget>[
                for (final option in <ThemeMode>[
                  ThemeMode.dark,
                  ThemeMode.light,
                  ThemeMode.system,
                ])
                  SettingsRadioTile<ThemeMode>(
                    value: option,
                    groupValue: mode,
                    title: ThemeModeService.label(option),
                    subtitle: switch (option) {
                      ThemeMode.dark => 'الافتراضي — أريح للعين بالليل',
                      ThemeMode.light => 'خلفية بيضاء',
                      ThemeMode.system => 'بيتبع إعداد الموبايل',
                    },
                    onSelected: (value) => ThemeModeService.instance.set(value),
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                context.spacing.xl,
                context.spacing.lg,
                context.spacing.xl,
                0,
              ),
              child: Text(
                'الاختيار بيتحفظ على الجهاز، وبيتطبق على كل الشاشات.',
                style: context.texts.bodySmall,
              ),
            ),
          ],
        ),
      )),
      ),
    );
  }
}
