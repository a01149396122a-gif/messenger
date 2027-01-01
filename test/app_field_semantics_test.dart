import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/app_field.dart';
import 'package:messenger/theme/app_theme.dart';

/// حقل البحث كان بيتعلن **مرتين** في شجرة الوصول بنفس الليبل، وواحدة منهم
/// بتتقري معطّلة (العقدة الخارجية مالهاش إجراءات تحرير).
void main() {
  testWidgets('حقل واحد بس في الشجرة، والليبل مرة واحدة',
      (WidgetTester tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: AppField(
          controller: controller,
          hintText: 'دوّر على محادثة أو رسالة',
          semanticLabel: 'دوّر على محادثة أو رسالة',
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final List<String> labels = <String>[];
    void visit(SemanticsNode node) {
      final SemanticsData data = node.getSemanticsData();
      if (data.hasFlag(SemanticsFlag.isTextField)) labels.add(data.label);
      node.visitChildren((SemanticsNode child) {
        visit(child);
        return true;
      });
    }

    visit(tester.binding.pipelineOwner.semanticsOwner!.rootSemanticsNode!);

    expect(labels.length, 1, reason: 'حقل نص واحد مش اتنين');
    expect(
      'دوّر على محادثة أو رسالة'.allMatches(labels.single).length,
      1,
      reason: 'الليبل ما يتكررش جوه نفس العقدة',
    );
    handle.dispose();
  });
}
