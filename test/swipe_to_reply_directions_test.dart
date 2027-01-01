import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/design/widgets/swipe_to_reply.dart';
import 'package:messenger/theme/app_theme.dart';

/// السحب للرد في الاتجاهين (زي واتساب).
///
/// قبل كده كان اتجاه واحد بس — ناحية نهاية السطر (في RTL: الشمال) — والسحب
/// يمين مالهوش أي رد، فالسحب كان بيبان «مش شغال» في نص الحالات. الاختبار
/// ده بيسحب **يمين** ويتأكد إن الرد بيتنفّذ.
Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    );

const Key bubbleKey = Key('bubble');

void main() {
  testWidgets('السحب يمين بيسلّح الرد (مش الشمال بس)', (tester) async {
    var replies = 0;
    await tester.pumpWidget(_app(
      SwipeToReply(
        onReply: () => replies++,
        child: Container(
          key: bubbleKey,
          width: 200,
          height: 48,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    ));

    final start = tester.getTopLeft(find.byKey(bubbleKey)).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(bubbleKey)),
    );
    await gesture.moveBy(const Offset(70, 0));
    await tester.pump();

    // الفقاعة بتتبع الصباع ناحية اليمين.
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, greaterThan(start + 10));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(replies, 1, reason: 'السحب يمين لازم يرد زي الشمال');
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, start);
  });

  testWidgets('السحب يمين أقل من الحد مابيبعتش رد', (tester) async {
    var replies = 0;
    await tester.pumpWidget(_app(
      SwipeToReply(
        onReply: () => replies++,
        child: Container(
          key: bubbleKey,
          width: 200,
          height: 48,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    ));

    final start = tester.getTopLeft(find.byKey(bubbleKey)).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(bubbleKey)),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(replies, 0, reason: 'تحت الحد مفيش رد');
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, start);
  });

  testWidgets('عكس الاتجاه في نص السحب بيرجّع الفقاعة من غير رد',
      (tester) async {
    setMotionEnabled(false);
    addTearDown(() => setMotionEnabled(true));

    var replies = 0;
    await tester.pumpWidget(_app(
      SwipeToReply(
        onReply: () => replies++,
        child: Container(
          key: bubbleKey,
          width: 200,
          height: 48,
          color: const Color(0xFFFFFFFF),
        ),
      ),
    ));

    final start = tester.getTopLeft(find.byKey(bubbleKey)).dx;
    final gesture = await tester.startGesture(
      tester.getCenter(find.byKey(bubbleKey)),
    );
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();

    // الحركتين المتعاكستين ما بيتجمعوش: الفقاعة رجعت لأولها.
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, closeTo(start, 1));

    await gesture.up();
    await tester.pump();
    expect(replies, 0);
  });
}
