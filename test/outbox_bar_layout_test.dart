import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/chat_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// شريط «مفيش نت / رفضها السيرفر» + «حاول تاني» كانوا على طرفي الشاشة
/// (المسافة بينهم ~1150px على 1280). المفروض يبقوا مجموعة واحدة متوسّطة.
/// حدود الحروف المرسومة فعليًا (مش صندوق الودجت).
Rect _glyphs(WidgetTester tester, String text) {
  final para = tester.renderObject<RenderParagraph>(find.text(text));
  final length = para.text.toPlainText().length;
  final boxes = para.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: length),
  );
  var left = double.infinity;
  var right = -double.infinity;
  for (final b in boxes) {
    final global = para.localToGlobal(Offset(b.left, 0)).dx;
    final globalRight = para.localToGlobal(Offset(b.right, 0)).dx;
    left = global < left ? global : left;
    right = globalRight > right ? globalRight : right;
  }
  return Rect.fromLTRB(left, 0, right, 1);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.physicalSize = Size(width, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: OutboxBar(
              failed: 1,
              pending: 2,
              onRetry: () {},
              onRetryPending: () {},
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  for (final width in const <double>[1280, 412, 320]) {
    testWidgets('السبب والزرار جنب بعض — ${width.toInt()}', (tester) async {
      await pump(tester, width);
      // بنقيس الحروف المرسومة نفسها (مش صندوق الودجت): صندوق النص
      // المتمدّد بيمتد لعرض الشاشة حتى لو الحروف على طرف واحد.
      // النص اتغيّر: الشريط بيقول «السيرفر رفض رسالة» (countLabel) بدل
      // «رسالة السيرفر رفضها». القياس نفسه (المسافة بين السبب والزرار).
      final label = _glyphs(tester, 'السيرفر رفض رسالة');
      final button = _glyphs(tester, 'حاول تاني');
      // RTL: نص السبب على يمين الزرار.
      // أقرب مسافة بين الحروف في الاتجاهين (RTL أو LTR).
      final gap = math.min(
        (button.left - label.right).abs(),
        (label.left - button.right).abs(),
      );
      expect(gap, lessThan(40),
          reason: 'المسافة بين السبب والزرار $gap px — متفرّقين على الشاشة');
      final groupCenter =
          (math.min(label.left, button.left) + math.max(label.right, button.right)) / 2;
      expect((groupCenter - width / 2).abs(), lessThan(width * 0.25),
          reason: 'المجموعة مش متوسّطة (مركزها $groupCenter من $width)');
    });
  }
}
