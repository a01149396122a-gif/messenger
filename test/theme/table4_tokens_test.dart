// جدول ٤ في المواصفة: التوكنز مش أرقام في ملف، ليها أثر على الشاشة.
//
// قبل كده كان الملف ده بيقارن أرقام: `Sizes.sheetHandleWidth == 36`،
// `c.selectedRowBg == Color.alphaBlend(...)`. المقارنة دي بتعدّي حتى لو
// الودجت مبقتش تستخدم التوكن. (ملاحظة: كان مكتوب هنا إن
// `Sizes.progressBarHeight` بيطلع 2.18 على الويب — ده غلط: التوكن
// `static const double = 3` ومالوش أي حساب. الرقم 2.18 بتاع
// `Sizes.waveformBarWidth`/`waveformBarGap` = نص الـpitch 4.36.)
//
// الاختبار هنا بيقيس اللي بيترسم فعلًا: مقبض الشيت بمقاسه، وخلفية الصف
// المحدد بلونها، وتباين النص فوقها.
//
// بيتشغل بـ: flutter test test/theme/table4_tokens_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/app_empty_state.dart';
import 'package:messenger/design/widgets/rs_bottom_sheet_frame.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/theme/status_tokens.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double hi = la > lb ? la : lb;
  final double lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

Future<void> _pump(WidgetTester tester, Widget child, {ThemeData? theme}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: theme ?? AppTheme.dark(),
    home: Scaffold(body: child),
  ));
  await tester.pump();
}

void main() {
  testWidgets('مقبض الشيت بيترسم بمقاسه من التوكنز', (WidgetTester tester) async {
    await _pump(
      tester,
      const Align(
        alignment: Alignment.bottomCenter,
        child: RsBottomSheetFrame(child: Text('محتوى')),
      ),
    );

    // المقبض هو الـContainer الوحيد جوه الإطار بمقاس 36×4. بنقرا الـ
    // constraints بتاعته: الـmargin (8 فوق وتحت) جزء من الصندوق نفسه،
    // فمقاس الـrender بيطلع 36×20 والمقبض المرسوم جوّه 36×4.
    final List<BoxConstraints> boxes = <BoxConstraints>[
      for (final Container container in tester
          .widgetList<Container>(find.descendant(
            of: find.byType(RsBottomSheetFrame),
            matching: find.byType(Container),
          )))
        if (container.constraints != null) container.constraints!,
    ];
    expect(
      boxes.where((BoxConstraints b) =>
          b.maxWidth == 36 &&
          b.minWidth == 36 &&
          b.maxHeight == 4 &&
          b.minHeight == 4).length,
      1,
      reason: 'المقبض مش 36×4 — الـconstraints اللي اترسمت: $boxes',
    );
  });

  testWidgets('خلفية الصف المحدد بتيجي من الباليت، ونصها مقروء',
      (WidgetTester tester) async {
    for (final MapEntry<String, ThemeData> entry in <String, ThemeData>{
      'light': AppTheme.light(),
      'dark': AppTheme.dark(),
    }.entries) {
      await _pump(
        tester,
        AppEmptyState(
          icon: Icons.chat_bubble_outline_rounded,
          title: 'مفيش رسايل',
          description: 'ابدأ الكلام',
        ),
        theme: entry.value,
      );

      final BuildContext context = tester.element(find.byType(AppEmptyState));
      final AppColors palette = Theme.of(context).extension<AppColors>()!;

      // الدايرة في الحالة الفاضية بتترسم بـ`selectedRowBg`.
      final Container circle = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(AppEmptyState),
              matching: find.byType(Container),
            )
            .first,
      );
      final BoxDecoration decoration = circle.decoration! as BoxDecoration;
      expect(decoration.color, palette.selectedRowBg,
          reason: '${entry.key}: الودجت مش بتستخدم لون الباليت');

      // التباين بيتقاس على اللون النهائي اللي بيوصل للشاشة. `selectedRowBg`
      // في الثيم الموزّع شفاف (16% من accentSoft)، وقياسه خام بـ
      // `computeLuminance()` بيقرا لمعان الـRGB بتاعه لوحده مش لمعان اللي
      // بيترسم فوق السطح، وده اللي كان بيطلع 2.03 في الوضعين. التباين
      // الحقيقي بعد التركيب فوق `surface` هو اللي بيتفرض تحت، بحد 4.5:1.
      final Color selectionBackdrop =
          Color.alphaBlend(palette.selectedRowBg, palette.surface);
      final double ratio = _contrast(palette.textPrimary, selectionBackdrop);
      expect(ratio, greaterThanOrEqualTo(4.5),
          reason: '${entry.key}: نص الصف المحدد تباينه '
              '${ratio.toStringAsFixed(2)}:1 (أقل من 4.5:1)');
    }
  });

  testWidgets('الوضع الغامق بيدّي خلفية تحديد مختلفة عن الفاتح',
      (WidgetTester tester) async {
    await _pump(tester, const SizedBox.shrink());
    expect(
      AppTheme.emeraldDark.selectedRowBg,
      isNot(equals(AppTheme.emeraldLight.selectedRowBg)),
      reason: 'نفس اللون في الوضعين — التمييز ضاع في واحد منهم',
    );
    // اللون ده مش رقم ثابت في الباليت: بيتحسب من primary فوق surface.
    expect(
      AppTheme.emeraldDark.selectedRowBg,
      Color.alphaBlend(
        AppTheme.emeraldDark.primary
            .withValues(alpha: Opacities.a14),
        AppTheme.emeraldDark.surface,
      ),
    );
  });

  group('قيود العرض والفصل من جدول ٤', () {
    test('قيود العرض والفصل', () {
      expect(Layout.maxWidthForm, 460);
      expect(Layout.maxWidthList, 720);
      expect(Layout.maxWidthChat, 860);
      expect(Layout.maxWidthSheet, 560);
      expect(Layout.bubbleMaxWidthWide, 520);
      expect(Layout.webBreakpointMedium, 600);
      expect(Layout.webBreakpointWide, 960);
      expect(Layout.webBreakpoints, <double>[600, 960]);
      expect(Layout.textScaleCompactThreshold, 1.6);
      expect(Layout.swipeReplyThreshold, 64);
    });
  });

  group('الحالة النصية', () {
    test('storyTextOnBright ثابت #111B21 في الوضعين', () {
      expect(StatusTokens.light.storyTextOnBright, const Color(0xFF111B21));
      expect(StatusTokens.dark.storyTextOnBright, const Color(0xFF111B21));
    });

    test('النص الغامق فوق ألوان الحالة الفاتحة يعدّي 4.5:1', () {
      const brightBackdrops = <Color>[
        Color(0xFFFF7B7B),
        Color(0xFFFFD166),
        Color(0xFF7BD1A6),
        Color(0xFF8AB6FF),
        Color(0xFFC9A7FF),
      ];
      for (final bg in brightBackdrops) {
        expect(
          _contrast(const Color(0xFF111B21), bg),
          greaterThanOrEqualTo(4.5),
          reason: 'خلفية $bg',
        );
      }
    });
  });
}
