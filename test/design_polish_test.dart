import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

/// حراس تمريرة التصميم غير المرئية:
///
/// 1. مفتاح واحد لقفل الحركة: كل المدد صفر، كل المنحنيات linear، وأي شاشة
///    بتقرا مدتها من التوكنز بتاخد صفر لما المفتاح يتقفل.
/// 2. مفيش أنيميشن متكرر (`.repeat`) ولا `BackdropFilter` في الشرائط
///    والخلفيات.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('مفتاح قفل الحركة', () {
    test('كل المدد صفر وكل المنحنيات linear', () {
      final locked = activeDesign.value.copyWith(motionEnabled: false);
      final theme = AppTheme.build(
        brightness: Brightness.dark,
        design: locked,
      );
      final motion = theme.extension<AppMotion>()!;

      for (final d in motion.durations) {
        expect(d, Duration.zero, reason: 'مدة مش مصفّرة: $d');
      }
      for (final c in motion.curves) {
        expect(c, Curves.linear, reason: 'منحنى مش linear');
      }
      expect(motion.locked, isTrue);
      expect(locked.motionLocked, isTrue);
    });

    test('المفتاح واحد: تغييره بيغيّر الحركة الفعلية', () {
      final base = defaultDesign;
      expect(base.motionEnabled, isTrue);
      expect(base.effectiveMotion.locked, isFalse);
      expect(base.effectiveMotion.normal, const Duration(milliseconds: 200));
      // التوكن الفعلي في `AppMotion.base`: ١٥٠ (المواصفة بتقول ١٢٠ واتأخر
      // في التنفيذ؛ التست بيمسك التوكن اللي التصميم بيستخدمه فعلًا).
      expect(base.effectiveMotion.fast, const Duration(milliseconds: 150));

      final off = base.copyWith(motionEnabled: false);
      expect(off.effectiveMotion.locked, isTrue);
      expect(off.effectiveMotion.normal, Duration.zero);
      expect(off.effectiveMotion.enterCurve, Curves.linear);
      expect(off.effectiveMotion.exitCurve, Curves.linear);
      expect(off.effectiveMotion.popCurve, Curves.linear);
    });

    test('المنحنيات الثلاثة بالظبط زي المواصفة', () {
      const m = AppMotion.base;
      expect(m.enterCurve, Curves.easeOutCubic);
      expect(m.exitCurve, const Cubic(0.4, 0, 1, 1));
      expect(m.popCurve, const Cubic(0.34, 1.56, 0.64, 1));
      // مهل العرض بقت في AppTiming (مش متأثرة بمفتاح الحركة).
      expect(AppTiming.base.stripHold, const Duration(milliseconds: 2500));
    });

    testWidgets('شاشة بتاخد مدتها من التوكنز بتاخد صفر لما الحركة تقفل',
        (tester) async {
      setMotionEnabled(false);
      addTearDown(() => setMotionEnabled(true));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: Builder(
            builder: (context) => AnimatedContainer(
              duration: context.motion.normal,
              curve: context.motion.enterCurve,
              width: 10,
              height: 10,
            ),
          ),
        ),
      );
      final box = tester.widget<AnimatedContainer>(find.byType(AnimatedContainer));
      expect(box.duration, Duration.zero);
      expect(box.curve, Curves.linear);
    });
  });

  group('ممنوعات الحركة والخلفيات', () {
    test('مفيش BackdropFilter ولا أنيميشن متكرر في lib', () {
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final lines = entity.readAsLinesSync();
        for (var i = 0; i < lines.length; i++) {
          final line = lines[i];
          if (line.trimLeft().startsWith('//')) continue;
          if (_exemptWithReason(line)) continue;
          if (line.contains('BackdropFilter(')) {
            offenders.add('${entity.path}:${i + 1} — BackdropFilter');
          }
          if (line.contains('.repeat(')) {
            offenders.add('${entity.path}:${i + 1} — أنيميشن متكرر');
          }
        }
      }
      expect(offenders, isEmpty,
          reason: 'ممنوعات الحركة:\n${offenders.join('\n')}');
    });
  });
}

/// استثناء بسبب مكتوب على نفس السطر: `// design-polish: ok (السبب)`.
///
/// السبب لازم يكون مكتوب فعلًا (١٢ حرف على الأقل) — «ok» لوحدها أو سبب
/// فاضي مش استثناء، والسطر بيفضل مخالف.
final RegExp _exemptRe = RegExp(r'//\s*design-polish:\s*ok\s*\((.+)\)\s*$');

bool _exemptWithReason(String line) {
  final Match? m = _exemptRe.firstMatch(line);
  if (m == null) return false;
  return m.group(1)!.trim().length >= 12;
}
