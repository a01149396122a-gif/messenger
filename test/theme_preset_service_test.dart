import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/theme_preset_service.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';

void main() {
  tearDown(() {
    // أي تست بيلعب في الباليت بيرجّع الحالة الافتراضية بعد ما يخلص.
    ThemePresetService.instance.apply(ThemePreset.emerald);
  });

  test('تبديل الباليت بيحدّث activePreset وactiveDesign مع بعض', () {
    ThemePresetService.instance.apply(ThemePreset.ocean);

    expect(activePreset.value, ThemePreset.ocean);
    expect(activeDesign.value.id, 'ocean');

    ThemePresetService.instance.apply(ThemePreset.emerald);

    expect(activePreset.value, ThemePreset.emerald);
    expect(activeDesign.value.id, 'emerald');
  });

  test('الثيم بيقرا الباليت الحالية على طول (تبديل فوري)', () {
    final ThemeData emerald = AppTheme.light();
    expect(emerald.colorScheme.primary, AppTheme.emeraldLight.primary);

    ThemePresetService.instance.apply(ThemePreset.ocean);

    final ThemeData ocean = AppTheme.light();
    expect(ocean.colorScheme.primary, AppTheme.oceanLight.primary);
    expect(ocean.colorScheme.primary, isNot(emerald.colorScheme.primary));
  });

  test('القراءة من التخزين: ocean بس، وأي حاجة تانية زمردي', () {
    expect(ThemePresetService.parse('ocean'), ThemePreset.ocean);
    expect(ThemePresetService.parse('emerald'), ThemePreset.emerald);
    expect(ThemePresetService.parse(null), ThemePreset.emerald);
    expect(ThemePresetService.parse('حاجة تانية'), ThemePreset.emerald);
  });

  test('الاسم العربي للباليت', () {
    expect(ThemePresetService.label(ThemePreset.emerald), 'زمردي');
    expect(ThemePresetService.label(ThemePreset.ocean), 'أزرق');
  });
}
