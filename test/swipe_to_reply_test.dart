import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/swipe_to_reply.dart';

/// اختبار السحب للرد (جدول ٢ صف ٣٨): الفقاعة بتتبع الصباع، والرد بيتنفّذ
/// بعد الحد بس، وبترجع مكانها في الحالتين.
///
/// الواجهة عربي (RTL)، فناحية النهاية = الشمال: السحب المسموح dx سالب.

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
  testWidgets('الفقاعة بتتحرك مع الصباع وترجع لو ساب قبل الحد', (tester) async {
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
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();

    // بتتبع الصباع، مش واقفة مكانها.
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, lessThan(start - 10));

    await gesture.up();
    await tester.pumpAndSettle();

    expect(replies, 0, reason: 'تحت الحد مفيش رد');
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, start);
  });

  testWidgets('الرد بيتنفّذ لما يعدّي الحد', (tester) async {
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
    await gesture.moveBy(const Offset(-70, 0));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(replies, 1);
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, start);
  });

  testWidgets('السحب مش بيعدّي أقصى مسافة u64', (tester) async {
    await tester.pumpWidget(_app(
      SwipeToReply(
        onReply: () {},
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
    await gesture.moveBy(const Offset(-400, 0));
    await tester.pump();

    final moved = tester.getTopLeft(find.byKey(bubbleKey)).dx - start;
    expect(moved, lessThanOrEqualTo(SwipeToReply.maxDrag));

    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('مفتاح الحركة مقفول: مفيش تأخير في الرجوع', (tester) async {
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
    await gesture.moveBy(const Offset(-70, 0));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    expect(replies, 1);
    expect(tester.getTopLeft(find.byKey(bubbleKey)).dx, start);
  });
}
