import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/status/status_composer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// عدد عقود «حقل نص» في شجرة الوصول الحالية.
int textFieldNodes(WidgetTester tester) {
  final root = tester.binding.pipelineOwner.semanticsOwner?.rootSemanticsNode;
  if (root == null) return 0;
  var count = 0;
  void visit(SemanticsNode node) {
    if (node.getSemanticsData().hasFlag(SemanticsFlag.isTextField)) count++;
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  visit(root);
  return count;
}

void main() {
  Future<void> pumpHost(WidgetTester tester) async {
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
                    builder: (_) => StatusComposerScreen(
                        repository: FakeStatusRepository()),
                  ),
                ),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('حقل نص الحالة بيخرج من شجرة الوصول لما شاشة تانية تغطيه',
      (tester) async {
    final handle = tester.ensureSemantics();
    await pumpHost(tester);

    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'نص سري');
    await tester.pumpAndSettle();

    // وهو في المقدمة: الحقل موجود في الشجرة.
    expect(textFieldNodes(tester), greaterThan(0));

    // شاشة تانية تغطيه: مفيش حقل نص بيتقرا من ورا الشاشة.
    tester.state<NavigatorState>(find.byType(Navigator)).push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Center(child: Text('فوق'))),
          ),
        );
    await tester.pumpAndSettle();

    expect(
      textFieldNodes(tester),
      0,
      reason: 'فيه حقل نص شبح في شجرة الوصول',
    );

    handle.dispose();
  });
}
