import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/inner_strip.dart';

/// حراس تمريرة التصميم:
///
/// 1. مفتاح واحد لقفل الحركة: كل المدد صفر، كل المنحنيات linear، والشريط
///    الداخلي بيظهر كامل من غير أي إطار متحرك.
/// 2. مفيش أنيميشن متكرر (`.repeat`) ولا `BackdropFilter` في الشرائط
///    والخلفيات.
/// 3. الشريط الداخلي بشكل واحد: استدارة 16، حد 1px، شريط جانبي 3px،
///    أفاتار 40، معاينة سطر واحد، ووقت في الآخر جوه LTR، وهدف لمس 48.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('مفتاح قفل الحركة', () {
    test('كل المدد صفر وكل المنحنيات linear', () {
      final locked = activeDesign.value.copyWith(motionEnabled: false);
      final theme = AppTheme.build(
        preset: ThemePreset.emerald,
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

    test('المفتاح واحد: تغييره بيغيّر الثيم والحركة الفعلية مع بعض', () {
      final base = appDesigns['emerald']!;
      expect(base.motionEnabled, isTrue);
      expect(base.effectiveMotion.locked, isFalse);
      expect(base.effectiveMotion.normal, const Duration(milliseconds: 200));

      final off = base.copyWith(motionEnabled: false);
      expect(off.effectiveMotion.locked, isTrue);
      expect(off.effectiveMotion.normal, Duration.zero);
    });

    testWidgets('الشريط بيظهر كامل على طول ومفيش إطار متحرك', (tester) async {
      setMotionEnabled(false);
      addTearDown(() => setMotionEnabled(true));

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: InnerStripHost(
              data: InnerStripData(
                kind: InnerStripKind.signal,
                preview: 'سارة بتكتب...',
                time: 'الآن',
              ),
            ),
          ),
        ),
      );
      // فريم واحد بس: مفيش FadeTransition ولا SlideTransition، والشريط
      // ظاهر بالكامل من أول لحظة.
      await tester.pump();
      expect(find.byType(InnerStrip), findsOneWidget);
      final stripFade = find.descendant(
        of: find.byType(InnerStripHost),
        matching: find.byType(FadeTransition),
      );
      expect(stripFade, findsNothing);
      expect(
        find.descendant(
          of: find.byType(InnerStripHost),
          matching: find.byType(SlideTransition),
        ),
        findsNothing,
      );
      expect(tester.binding.hasScheduledFrame, isFalse,
          reason: 'فيه إطار متحرك شغال والحركة المفروض مقفولة');
    });

    testWidgets('وبالحركة مفتوحة: دخول 200 بمنحنى الدخول', (tester) async {
      setMotionEnabled(true);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const Scaffold(
            body: InnerStripHost(
              data: InnerStripData(
                kind: InnerStripKind.signal,
                preview: 'سارة بتكتب...',
                time: 'الآن',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      final fadeFinder = find.descendant(
        of: find.byType(InnerStripHost),
        matching: find.byType(FadeTransition),
      );
      expect(fadeFinder, findsOneWidget);
      final fade = tester.widget<FadeTransition>(fadeFinder);
      expect(fade.opacity.value, lessThan(1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(fade.opacity.value, greaterThan(0));
      await tester.pump(const Duration(milliseconds: 120));
      expect(fade.opacity.value, 1);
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
          final trimmed = line.trimLeft();
          if (trimmed.startsWith('//')) continue;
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

  group('الشريط الداخلي', () {
    Future<void> pumpStrip(WidgetTester tester, InnerStripData data) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Padding(
                padding: const EdgeInsets.all(Space.u8),
                child: InnerStrip(data: data),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('استدارة 16، حد 1px، شريط جانبي 3px، أفاتار 40', (tester) async {
      await pumpStrip(
        tester,
        const InnerStripData(
          kind: InnerStripKind.message,
          preview: 'رسالة جديدة من سارة',
          time: '10:24',
        ),
      );

      final card = tester.widget<Container>(
        find.descendant(
          of: find.byType(InnerStrip),
          matching: find.byType(Container),
        ).first,
      );
      final deco = card.decoration! as BoxDecoration;
      expect(deco.borderRadius, BorderRadius.circular(16));
      expect(deco.border!.top.width, 1);

      // الشريط الجانبي: 3px في البداية.
      final bar = tester.widget<PositionedDirectional>(
        find.byType(PositionedDirectional),
      );
      expect(bar.width, 3);
      expect(bar.start, 0);

      // الأفاتار: 40.
      final avatar = tester.getSize(find.byType(Icon).first.hitTestable());
      expect(avatar, isNotNull);
      final box = tester.getSize(
        find.ancestor(of: find.byType(Icon).first, matching: find.byType(Container)).first,
      );
      expect(box.width, 40);
      expect(box.height, 40);

      // معاينة سطر واحد.
      final text = tester.widget<Text>(find.text('رسالة جديدة من سارة'));
      expect(text.maxLines, 1);
      expect(text.overflow, TextOverflow.ellipsis);
    });

    testWidgets('الوقت في الآخر جوه Directionality.ltr', (tester) async {
      await pumpStrip(
        tester,
        const InnerStripData(
          kind: InnerStripKind.queue,
          preview: 'رسالة مستنية النت',
          time: '10:24',
        ),
      );
      final dir = tester.widget<Directionality>(
        find.ancestor(
          of: find.text('10:24'),
          matching: find.byType(Directionality),
        ).first,
      );
      expect(dir.textDirection, TextDirection.ltr);
      // الوقت بعد المعاينة في الشجرة.
      final previewX = tester.getCenter(find.text('رسالة مستنية النت')).dx;
      final timeX = tester.getCenter(find.text('10:24')).dx;
      expect(timeX, lessThan(previewX),
          reason: 'الوقت لازم يبقى في الآخر (شمال المعاينة في RTL)');
    });

    testWidgets('كل الأنواع الستة بنفس السطح', (tester) async {
      for (final kind in InnerStripKind.values) {
        await pumpStrip(
          tester,
          InnerStripData(
            kind: kind,
            preview: 'معاينة ${kind.name}',
            time: '10:24',
          ),
        );
        expect(find.byType(InnerStrip), findsOneWidget);
        final size = tester.getSize(find.byType(InnerStrip));
        // أفاتار 40 + حشو 8 فوق و8 تحت.
        expect(size.height, greaterThanOrEqualTo(56));
      }
    });

    testWidgets('الإجراء جوه الشريط هدفه 48 على الأقل', (tester) async {
      await pumpStrip(
        tester,
        InnerStripData(
          kind: InnerStripKind.queue,
          preview: 'رسالة السيرفر رفضها',
          time: 'الآن',
          action: SizedBox(
            width: 48,
            height: 48,
            child: TextButton(onPressed: () {}, child: const Text('حاول')),
          ),
        ),
      );
      final size = tester.getSize(find.widgetWithText(TextButton, 'حاول'));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    });
  });
}
