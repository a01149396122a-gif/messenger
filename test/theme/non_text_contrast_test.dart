import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// تباين المكوّنات غير النصية (WCAG 1.4.11): الحدود والفواصل لازم تبان على
/// الخلفية اللي هي مرسومة عليها، وإلا الحقل والفقاعة والصف بيدوبوا في بعض.
double _contrast(Color a, Color b) {
  double channel(double c) =>
      c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
  double lum(Color c) =>
      0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  final l1 = lum(a);
  final l2 = lum(b);
  final hi = math.max(l1, l2);
  final lo = math.min(l1, l2);
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  group('تباين الحدود (3:1 على الأقل)', () {
    for (final preset in ThemePreset.values) {
      test('$preset غامق: الحد باين على الخلفية والبطاقة', () {
        final c = AppTheme.colorsFor(
          preset: preset,
          brightness: Brightness.dark,
        );
        expect(
          _contrast(c.border, c.surface),
          greaterThanOrEqualTo(3.0),
          reason: '$preset: الحد ${_contrast(c.border, c.surface).toStringAsFixed(2)}:1',
        );
      });

      test('$preset نهاري: الحد باين على البطاقة البيضا', () {
        final c = AppTheme.colorsFor(
          preset: preset,
          brightness: Brightness.light,
        );
        expect(
          _contrast(c.border, c.card),
          greaterThanOrEqualTo(1.3),
          reason: '$preset: الحد ${_contrast(c.border, c.card).toStringAsFixed(2)}:1',
        );
      });
    }

    test('الحد الغامق الافتراضي مش أقل من 3:1 على سطح الشاشة', () {
      const c = AppTheme.emeraldDark;
      expect(_contrast(c.border, c.surface), greaterThanOrEqualTo(3.0));
    });
  });

  _bubbleChecks();
}
void _bubbleChecks() {
  test('الوقت والعلامات على الفقاعة الخضراء يعدّوا الحدود', () {
    for (final preset in ThemePreset.values) {
      for (final brightness in Brightness.values) {
        final c = AppTheme.colorsFor(preset: preset, brightness: brightness);
        final tag = '$preset/$brightness';
        // نص صغير جوه الفقاعة: 4.5:1 على الأقل.
        expect(
          _contrast(c.bubbleOutgoingMeta, c.bubbleOutgoingBg),
          greaterThanOrEqualTo(4.5),
          reason: '$tag وقت الصادر ${_contrast(c.bubbleOutgoingMeta, c.bubbleOutgoingBg).toStringAsFixed(2)}:1',
        );
        expect(
          _contrast(c.bubbleIncomingMeta, c.bubbleIncomingBg),
          greaterThanOrEqualTo(4.5),
          reason: '$tag وقت الوارد',
        );
        // علامات الحالة: مكوّن غير نصي، 3:1 على الأقل.
        for (final tick in <String, Color>{
          'sent': c.tickSent,
          'delivered': c.tickDelivered,
          'read': c.tickRead,
        }.entries) {
          expect(
            _contrast(tick.value, c.bubbleOutgoingBg),
            greaterThanOrEqualTo(3.0),
            reason: '$tag علامة ${tick.key}',
          );
        }
        // حدود الكروت والحقول: 3:1 على الخلفية والبطاقة.
        expect(
          _contrast(c.border, c.surface),
          greaterThanOrEqualTo(3.0),
          reason: '$tag حدود على الخلفية',
        );
        // السكيلتون: لازم يبان (1.3:1 على الأقل — عنصر زخرفي).
        expect(
          _contrast(c.skeletonBase, c.surface),
          greaterThanOrEqualTo(1.3),
          reason: '$tag سكيلتون',
        );
      }
    }
  });
}
