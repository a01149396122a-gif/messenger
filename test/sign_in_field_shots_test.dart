@Tags(['golden'])
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';

/// حقول شاشة الدخول زي ما هي مكتوبة في sign_in_screen.dart بالظبط
/// (InputDecoration(labelText: ...) من غير أي تخصيص)، عشان نتأكد إن
/// التسمية العائمة مش مقطوعة على أضيق عرضين.
Widget _harness(ThemeData theme, {required bool focusEmail}) => MaterialApp(
      theme: theme,
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: <Widget>[
              TextFormField(
                autofocus: focusEmail,
                decoration: const InputDecoration(
                  labelText: 'الإيميل',
                  hintText: 'you@example.com',
                ),
              ),
              const SizedBox(height: 24),
              TextFormField(
                decoration: const InputDecoration(
                  labelText: 'الباسورد',
                  hintText: '6 حروف على الأقل',
                ),
              ),
            ],
          ),
        ),
      ),
    );

void main() {
  final sizes = <String, Size>{
    '320': const Size(320, 700),
    '412': const Size(412, 900),
  };

  for (final entry in sizes.entries) {
    for (final dark in <bool>[false, true]) {
      testWidgets('حقول الدخول ${entry.key} ${dark ? 'ليلي' : 'نهاري'}',
          (tester) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = entry.value;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          _harness(dark ? AppTheme.dark() : AppTheme.light(), focusEmail: true),
        );
        await tester.pumpAndSettle();

        // التسمية العائمة بتقعد على الحد نفسه (مركزها على خط الحد ±2px)،
        // والمسافات فوق وتحت متساوية فمفيش قص.
        final decorator = tester.getRect(find.byType(InputDecorator).first);
        final label = tester.getRect(find.text('الإيميل'));
        expect(label.height, greaterThan(0));
        expect((label.center.dy - decorator.top).abs(), lessThanOrEqualTo(2));
        final decoration = tester
            .widget<InputDecorator>(find.byType(InputDecorator).first)
            .decoration;
        expect(decoration.isDense, isFalse);
        final padding = decoration.contentPadding as EdgeInsets?;
        expect(padding, isNotNull);
        expect(padding!.top, padding.bottom);

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile('shots/sign_in_${entry.key}_${dark ? 'dark' : 'light'}.png'),
        );
      });
    }
  }
}
