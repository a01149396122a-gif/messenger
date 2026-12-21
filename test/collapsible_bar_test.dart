import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/collapsible_bar.dart';

/// شريط الرد وشريط الكتابة (صف ١٣ و١٥): بيفتح في 200ms وبيقفل في 120ms،
/// والمحتوى بيفضل موجود وهو بينطوي.

Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('مخفي: ارتفاعه صفر. ظاهر: بيرتفع. وقفله بيرجع لصفر', (tester) async {
    await tester.pumpWidget(_app(
      const Column(
        children: <Widget>[
          CollapsibleBar(
            visible: false,
            child: SizedBox(height: 48, child: Text('رد')),
          ),
          Expanded(child: SizedBox()),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CollapsibleBar)).height, 0);

    // نفتحه.
    await tester.pumpWidget(_app(
      const Column(
        children: <Widget>[
          CollapsibleBar(
            visible: true,
            child: SizedBox(height: 48, child: Text('رد')),
          ),
          Expanded(child: SizedBox()),
        ],
      ),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = tester.getSize(find.byType(CollapsibleBar)).height;
    expect(mid, greaterThan(0));
    expect(mid, lessThan(48));

    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CollapsibleBar)).height, 48);

    // ونقفله.
    await tester.pumpWidget(_app(
      const Column(
        children: <Widget>[
          CollapsibleBar(
            visible: false,
            child: SizedBox(height: 48, child: Text('رد')),
          ),
          Expanded(child: SizedBox()),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(CollapsibleBar)).height, 0);
  });

  testWidgets('مفتاح الحركة مقفول: بيفتح ويقفل على طول', (tester) async {
    setMotionEnabled(false);
    addTearDown(() => setMotionEnabled(true));

    await tester.pumpWidget(_app(
      const Column(
        children: <Widget>[
          CollapsibleBar(
            visible: true,
            child: SizedBox(height: 48, child: Text('رد')),
          ),
          Expanded(child: SizedBox()),
        ],
      ),
    ));
    await tester.pump();
    expect(tester.getSize(find.byType(CollapsibleBar)).height, 48);
  });
}
