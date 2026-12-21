@TestOn('browser')
library;

import 'dart:html' as html;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// على الويب بس: هل عنصر الإدخال بتاع المحرك بيتشال لما الكومبوزر يقفل؟
void main() {
  int inputs() => html.document.querySelectorAll('input, textarea').length;

  testWidgets('فتح وقفل الكومبوزر ٣ مرات ما بيسيبش عناصر إدخال', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<bool>(
                    builder: (_) =>
                        StatusComposerScreen(repository: FakeStatusRepository()),
                  ),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );

    // ignore: avoid_print
    print('INPUTS_BEFORE=${inputs()}');

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('فتح'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'حالة $i');
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();
      // ignore: avoid_print
      print('INPUTS_AFTER_CYCLE_${i + 1}=${inputs()}');
    }

    expect(inputs(), 0);
  });

  testWidgets('نفس الحكاية من شريط الحالات زي التطبيق', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusTray(
            repository: FakeStatusRepository(),
            me: const AppUser(
              id: 'me',
              username: 'me',
              displayName: 'أنا',
              onboarded: true,
            ),
            now: () => DateTime(2026, 12, 20, 18),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('إضافة حالة'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'حالة $i');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('إغلاق'));
      await tester.pumpAndSettle();
      // ignore: avoid_print
      print('TRAY_INPUTS_AFTER_CYCLE_${i + 1}=${inputs()}');
    }

    expect(inputs(), 0);
  });
}
