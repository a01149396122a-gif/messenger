import 'package:flutter/material.dart';

import '../../data/theme_mode_service.dart';
import '../../design/app_design.dart';
import '../../theme/app_palette.dart';
import '../../theme/palette_store.dart';
import '../../theme/tokens.dart';
import 'settings_widgets.dart';
import '../../core/settings/app_settings_store.dart';

/// المظهر: داكن (الافتراضي) / فاتح / حسب النظام.
class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override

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
                // الباليتات دي هي اللي التطبيق بيقرا منها فعلًا
                // (`PaletteStore.current` ← `AppTheme.build`). الاختيار
                // بيتطبق فورًا وبيتحفظ على الجهاز.
                ValueListenableBuilder<AppPalette>(
                  valueListenable: PaletteStore.current,
                  builder: (context, current, _) => Column(
                    children: <Widget>[
                      for (final palette in AppPalette.presets)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(
                            bottom: Space.u8,
                          ),
                          child: _PaletteCard(
                            palette: palette,
                            selected: current.name == palette.name,
                            onTap: () => PaletteStore.select(palette),
                          ),
                        ),
                    ],
                  ),
                ),
                const SettingsSectionLabel('ألوان التطبيق'),
                SettingsCard(
                  children: <Widget>[
                    // الوضع الفاتح مقفول: `AppTheme.colors()` بياخد الأسطح
                    // من الباليتة مهما كان الـbrightness، فاختيار «فاتح»
                    // كان بيحفظ ويسيب الشاشات داكنة — زرار ميّت. هنرجّعه
                    // لما يبقى ليه باليتة فاتحة حقيقية.
                    for (final option in <ThemeMode>[
                      ThemeMode.dark,
                      ThemeMode.system,
                    ])
                      SettingsRadioTile<ThemeMode>(
                        value: option,
                        groupValue: mode,
                        title: ThemeModeService.label(option),
                        // الوضع الفاتح مفتوح: `AppTheme.light()` جاهز،
                        // والخيار كان مقفول بـ«سيتوفر قريبًا».
                        subtitle: switch (option) {
                          ThemeMode.dark => 'الافتراضي — أريح للعين بالليل',
                          ThemeMode.light => 'خلفية فاتحة وتباين أعلى في النور',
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

/// اسم الباليتة ووصفها في الشاشة.
///
/// الألوان نفسها **مش** هنا: بتتقرا من `AppPalette` نفسها (نفس اللي
/// التطبيق بيرسم بيها)، فمفيش نسخة تانية تتفرّع.
const Map<String, String> paletteLabels = <String, String>{
  'waDark': 'واتساب داكن',
  'waOled': 'أسود صافي',
  'imperialOled': 'إمبراطوري',
  'golden': 'ذهبي',
};

const Map<String, String> paletteDescriptions = <String, String>{
  'waDark': 'الأخضر الكلاسيكي على خلفية داكنة — الافتراضي',
  'waOled': 'أسود OLED كامل، بيوفر بطارية على شاشات OLED',
  'imperialOled': 'أسود أعمق مع أخضر زمردي ولمسة ذهبية',
  'golden': 'فقاعات كريمي ولمسة ذهبية على خلفية داكنة',
};

/// بطاقة باليتة: معاينة بألوانها الحقيقية + الاسم + الوصف + علامة الاختيار.
class _PaletteCard extends StatelessWidget {
  const _PaletteCard({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: paletteLabels[palette.name] ?? palette.name,
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.r16),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: Space.u72),
          padding: const EdgeInsets.all(Space.u12),
          decoration: BoxDecoration(
            color: selected ? context.colors.accentGoldSubtle : context.colors.card,
            borderRadius: BorderRadius.circular(Radii.r16),
            border: Border.all(
              color: selected
                  ? context.colors.accentGoldBorder
                  : context.colors.border,
              width: selected ? Sizes.focusBorderWidth : Sizes.borderWidth,
            ),
            boxShadow: context.shadows.card,
          ),
          child: Row(
            children: <Widget>[
              _PalettePreview(palette: palette),
              SizedBox(width: context.spacing.md),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      paletteLabels[palette.name] ?? palette.name,
                      style: context.typography.listTitle,
                    ),
                    SizedBox(height: context.spacing.xs),
                    Text(
                      paletteDescriptions[palette.name] ?? '',
                      style: context.typography.caption.copyWith(
                        color: context.colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  size: Space.u20,
                  color: context.colors.accentGold,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// معاينة ٥٦×٤٠ بألوان الباليتة: الخلفية، فقاعة واردة، فقاعة صادرة،
/// ونقطة accent — كلها من `AppPalette` نفسها.
class _PalettePreview extends StatelessWidget {
  const _PalettePreview({required this.palette});

  final AppPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: Space.u56,
      height: Space.u40,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(Radii.r8),
        border: Border.all(color: palette.divider),
      ),
      child: Stack(
        children: <Widget>[
          Positioned(
            left: Space.u4,
            top: Space.u6,
            child: Container(
              width: Space.u24,
              height: Space.u10,
              decoration: BoxDecoration(
                color: palette.bubbleIn,
                borderRadius: BorderRadius.circular(Radii.r4),
              ),
            ),
          ),
          Positioned(
            right: Space.u4,
            bottom: Space.u6,
            child: Container(
              width: Space.u24,
              height: Space.u10,
              decoration: BoxDecoration(
                color: palette.bubbleOut,
                borderRadius: BorderRadius.circular(Radii.r4),
              ),
            ),
          ),
          Positioned(
            right: Space.u6,
            top: Space.u4,
            child: Container(
              width: Space.u6,
              height: Space.u6,
              decoration: BoxDecoration(
                color: palette.accent,
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
