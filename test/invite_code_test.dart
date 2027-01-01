import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/auth/invite_code_dialog.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

class _RejectedRepository extends FakeRepository {
  @override
  Future<bool> redeemInvite(String code) async => false;
}

Widget _app(FakeRepository repo, ValueChanged<bool> done, {ThemeData? theme}) {
  return MaterialApp(
    theme: theme ?? AppTheme.light(),
    debugShowCheckedModeBanner: false,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(child: InviteCodePrompt(repository: repo, onDone: done)),
      ),
    ),
  );
}

void main() {
  testWidgets('activates only after checking the normalized code',
      (tester) async {
    final repo = FakeRepository();
    final outcomes = <bool>[];
    await tester.pumpWidget(_app(repo, outcomes.add));
    await tester.tap(find.text('تفعيل'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب الكود الأول'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await tester.enterText(find.byType(TextField), 'abcd2345');
    await tester.tap(find.text('تفعيل'));
    await tester.pumpAndSettle();
    expect(repo.calls, ['redeemInvite:ABCD2345']);
    expect(outcomes, [true]);
  });

  testWidgets('rejected code stays on screen; skip does not activate',
      (tester) async {
    final outcomes = <bool>[];
    await tester.pumpWidget(_app(_RejectedRepository(), outcomes.add));
    await tester.enterText(find.byType(TextField), 'ABCD2345');
    await tester.tap(find.text('تفعيل'));
    await tester.pumpAndSettle();
    expect(find.textContaining('الكود ما اتفعّلش'), findsOneWidget);
    expect(outcomes, isEmpty);
    await tester.tap(find.text('بعدين'));
    expect(outcomes, [false]);
  });

  final renderPath = Platform.environment['INVITE_SHOT_PATH'];
  final fontPath = Platform.environment['INVITE_PREVIEW_FONT'];
  if (renderPath != null && fontPath != null) {
    testWidgets('invite screen visual preview', (tester) async {
      final font = FontLoader('Preview Arabic');
      final bytes = File(fontPath).readAsBytesSync();
      font.addFont(Future.value(ByteData.sublistView(bytes)));
      await font.load();
      final base = AppTheme.light();
      final text = base.textTheme.apply(fontFamily: 'Preview Arabic');
      final theme = base.copyWith(
        textTheme: text,
        dialogTheme: base.dialogTheme.copyWith(titleTextStyle: text.titleLarge),
        filledButtonTheme: FilledButtonThemeData(
            style: base.filledButtonTheme.style
                ?.copyWith(textStyle: WidgetStatePropertyAll(text.labelLarge))),
        textButtonTheme: TextButtonThemeData(
            style: base.textButtonTheme.style
                ?.copyWith(textStyle: WidgetStatePropertyAll(text.labelLarge))),
      );
      final key = GlobalKey();
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: _app(FakeRepository(), (_) {}, theme: theme),
      ));
      await tester.pumpAndSettle();
      await expectLater(
          find.byKey(key), matchesGoldenFile(Uri.file(renderPath)));
    });
  }
}
