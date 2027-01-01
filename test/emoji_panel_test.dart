// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/emoji_panel.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لوحة الإيموجي: أقسام، بحث، شريط أقسام، و«الأخيرة» اللي بتتحفظ.
void main() {
  Future<List<String>> pump(
    WidgetTester tester, {
    String query = '',
  }) async {
    tester.view.physicalSize = const Size(360, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final List<String> out = <String>[];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: EmojiPanel(
            searchQuery: query,
            onPick: out.add,
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    return out;
  }

  testWidgets('الأقسام وشريط الأقسام ظاهرين', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);

    expect(find.byKey(const ValueKey<String>('emoji_category_bar')),
        findsOneWidget);
    expect(find.text('الوجوه'), findsOneWidget);
    // أول إيموجي في أول قسم.
    expect(find.text('😀'), findsOneWidget);
  });

  testWidgets('الضغط على إيموجي بيرجّعه', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final List<String> out = await pump(tester);
    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();
    expect(out, <String>['😀']);
  });

  testWidgets('البحث بالعربي بيلاقي الإيموجي', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester, query: 'قهوة');
    expect(find.text('☕'), findsOneWidget);
    expect(find.text('😀'), findsNothing);
  });

  testWidgets('شريط الأقسام بيعرض قسم واحد بس', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey<String>('emoji_cat_القلوب')));
    await tester.pumpAndSettle();
    expect(find.text('القلوب'), findsOneWidget);
    expect(find.text('الوجوه'), findsNothing);
  });

  testWidgets('الشريط بيلوّن القسم المعروض بس', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);

    Color iconColor(String key) => tester
        .widget<Icon>(find.descendant(
          of: find.byKey(ValueKey<String>(key)),
          matching: find.byType(Icon),
        ))
        .color!;

    // الافتراضي: «الوجوه» هي المعروضة، فهي الملوّنة.
    // اللون المتوقع من توكنز الشجرة نفسها (textPrimary)، مش لون مثبت:
    // التست بيقيس العلاقة (المعروض بس هو الملوّن)، مش قيمة باليتة معيّنة.
    final AppColors tokens = tester.element(find.byType(EmojiPanel)).colors;
    expect(iconColor('emoji_cat_الوجوه'), tokens.textPrimary);
    expect(iconColor('emoji_cat_القلوب'), isNot(tokens.textPrimary));

    // وبعد اختيار «القلوب» التلوين بيتنقل معاها.
    await tester.tap(find.byKey(const ValueKey<String>('emoji_cat_القلوب')));
    await tester.pumpAndSettle();
    expect(iconColor('emoji_cat_القلوب'), tokens.textPrimary);
    expect(iconColor('emoji_cat_الوجوه'), isNot(tokens.textPrimary));
  });

  testWidgets('ترتيب الشريط: الوجوه أول والأخيرة آخر واحدة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);
    final double faces = tester
        .getCenter(find.byKey(const ValueKey<String>('emoji_cat_الوجوه')))
        .dx;
    final double recent = tester
        .getCenter(find.byKey(const ValueKey<String>('emoji_cat_الأخيرة')))
        .dx;
    // RTL: أول الشريط على اليمين.
    expect(faces, greaterThan(recent));
    expect(faces, greaterThan(300));
    expect(recent, lessThan(60));
  });

  testWidgets('الإيموجي المختار بيتحفظ في الأخيرة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await pump(tester);
    await tester.tap(find.text('😀'));
    await tester.pumpAndSettle();

    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList(recentEmojisKey), <String>['😀']);

    // وإعادة الفتح بتعرض «الأخيرة» فوق.
    await tester.pumpWidget(const SizedBox());
    await pump(tester);
    expect(find.text('الأخيرة'), findsOneWidget);
  });
}
