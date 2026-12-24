import 'package:flutter/material.dart';

import '../../data/theme_mode_service.dart';
import '../../data/theme_preset_service.dart';
import '../../design/app_design.dart';
import '../../theme/app_theme.dart';
import 'settings_widgets.dart';
import '../../core/settings/app_settings_store.dart';

/// المظهر: داكن (الافتراضي) / فاتح / حسب النظام.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override

  /// ألوان الباليت للعرض: نسخة الوضع الغامق عشان النقط تفضل بنفس اللون
  /// في الفاتح والغامق.
  AppColors _paletteOf(ThemePreset preset) =>
      preset == ThemePreset.emerald ? AppTheme.emeraldDark : AppTheme.oceanDark;

  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
        appBar: const SettingsAppBar('المظهر', divider: true),
        body: DesktopSettingsBody(
          child: SettingsScrollFade(
              child: ValueListenableBuilder<ThemeMode>(
            valueListenable: ThemeModeService.instance.mode,
            builder: (context, mode, _) => ListView(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u16,
                vertical: Space.u12,
              ),
              children: <Widget>[
                // بطاقتا الباليت: النشطة accentGoldSubtle بحد 2 accentGoldBorder،
                // وفيها عينتان 24: primary وaccentGold.
                const SettingsSectionLabel('باليت التطبيق'),
                ValueListenableBuilder<ThemePreset>(
                  valueListenable: activePreset,
                  builder: (context, preset, _) => Padding(
                    padding: EdgeInsetsDirectional.symmetric(
                      horizontal: Space.u16,
                    ),
                    child: Row(
                      children: <Widget>[
                        for (final option in ThemePreset.values)
                          Expanded(
                            child: Padding(
                              padding: EdgeInsetsDirectional.only(
                                start: option == ThemePreset.emerald
                                    ? 0
                                    : Space.u8,
                                end: option == ThemePreset.emerald
                                    ? Space.u8
                                    : 0,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(Radii.r16),
                                onTap: () =>
                                    ThemePresetService.instance.set(option),
                                child: Container(
                                  constraints: const BoxConstraints(
                                    minHeight: Space.u72,
                                  ),
                                  padding: const EdgeInsets.all(Space.u12),
                                  decoration: BoxDecoration(
                                    color: preset == option
                                        ? context.colors.accentGoldSubtle
                                        : context.colors.card,
                                    borderRadius:
                                        BorderRadius.circular(Radii.r16),
                                    border: Border.all(
                                      color: preset == option
                                          ? context.colors.accentGoldBorder
                                          : context.colors.border,
                                      width: preset == option
                                          ? Sizes.focusBorderWidth
                                          : Sizes.borderWidth,
                                    ),
                                    boxShadow: context.shadows.card,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Row(
                                        children: <Widget>[
                                          for (final dot in <Color>[
                                            // ألوان الباليت نفسها (نسخة الوضع
                                            // الغامق دايمًا: هي الألوان المشبعة)،
                                            // مش ألوان الثيم النشط — قبل كده في
                                            // الوضع الفاتح كانت النقطة الذهبية
                                            // بتطلع بنّي والنقط بتتغير مع الثيم.
                                            _paletteOf(option).primary,
                                            _paletteOf(option).accentGold,
                                          ])
                                            Padding(
                                              padding:
                                                  EdgeInsetsDirectional.only(
                                                end: Space.u6,
                                              ),
                                              child: Container(
                                                width: Space.u24,
                                                height: Space.u24,
                                                decoration: BoxDecoration(
                                                  color: dot,
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      SizedBox(height: context.spacing.xs),
                                      Text(
                                        ThemePresetService.label(option),
                                        style: context.typography.listTitle,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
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
                        // الوضع الفاتح مش جاهز: بيظهر كخيار مقفول ومكتوب
                        // تحته «سيتوفر قريبًا»، وضغطه مبيعملش حاجة.
                        enabled: option != ThemeMode.light,
                        subtitle: switch (option) {
                          ThemeMode.dark => 'الافتراضي — أريح للعين بالليل',
                          ThemeMode.light => 'سيتوفر قريبًا',
                          ThemeMode.system => 'بيتبع إعداد الموبايل',
                        },
                        onSelected: (value) =>
                            ThemeModeService.instance.set(value),
                      ),
                  ],
                ),
                // تقليل الحركة: بيقفل كل مدد ومنحنيات التطبيق من مكان واحد.
                const SettingsSectionLabel('الحركة'),
                ValueListenableBuilder<AppDesign>(
                  valueListenable: activeDesign,
                  builder: (context, design, _) => SettingsCard(
                    children: <Widget>[
                      SettingsSwitchTile(
                        icon: Icons.motion_photos_off_outlined,
                        title: 'تقليل الحركة',
                        subtitle: 'بيقلل الأنيميشن في كل الشاشات',
                        value: !design.motionEnabled,
                        onChanged: (reduce) =>
                            AppSettingsStore.instance.setReduceMotion(reduce),
                      ),
                    ],
                  ),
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
                    style: context.typography.caption.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )),
        ),
      ),
    );
  }
}
