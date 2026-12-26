import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_navigator.dart';

/// زرار «إغلاق» على شاشة المكالمة المنتهية لازم يرجّع المستخدم لمكانه.
///
/// ده اللي حصل على جهاز A: المكالمة خلصت، الشاشة فيها «إغلاق»، والضغطة
/// ماعملتش حاجة — الشاشة فضلت فوق المحادثة. السبب إن الشاشة كانت بتعتمد
/// على الحاضنة بس: `acknowledgeEnded` بترجع من غير حاجة لو المرحلة مش
/// `ended`، والـ`maybePop` بيترفض بسبب `PopScope(canPop: false)`.
void main() {
  testWidgets('dismissCallScreen بيشيل الشاشة بالـroute بتاعها', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('المحادثة'))),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    late BuildContext screenContext;
    unawaitedPush(navigator, (context) {
      screenContext = context;
      return const Scaffold(body: Text('شاشة المكالمة'));
    });
    await tester.pumpAndSettle();
    expect(find.text('شاشة المكالمة'), findsOneWidget);

    // نفس اللي الزرار بيعمله.
    dismissCallScreen(ModalRoute.of(screenContext));
    await tester.pumpAndSettle();

    expect(find.text('شاشة المكالمة'), findsNothing);
    expect(find.text('المحادثة'), findsOneWidget);
  });

  testWidgets('الشاشة اللي اتشالت خلاص: النداء التاني مش بيكسر حاجة',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('المحادثة'))),
    );
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));

    late BuildContext screenContext;
    unawaitedPush(navigator, (context) {
      screenContext = context;
      return const Scaffold(body: Text('شاشة المكالمة'));
    });
    await tester.pumpAndSettle();

    final route = ModalRoute.of(screenContext);
    dismissCallScreen(route);
    await tester.pumpAndSettle();
    dismissCallScreen(route);
    dismissCallScreen(null);
    await tester.pumpAndSettle();

    expect(find.text('شاشة المكالمة'), findsNothing);
  });
}

/// دفع بسيط من غير ما نستنى الـfuture (الـroute بيفضل مفتوح لحد ما يتشال).
void unawaitedPush(NavigatorState navigator, WidgetBuilder builder) {
  navigator.push<void>(
    PageRouteBuilder<void>(
      pageBuilder: (context, _, __) => builder(context),
      transitionDuration: Duration.zero,
    ),
  );
}
