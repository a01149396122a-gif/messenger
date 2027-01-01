// أداء: دخول صفوف القايمة بـFadeTransition/SlideTransition مش
// AnimatedOpacity/AnimatedSlide.
//
// الاتنين اللي قبل كده كانوا بيعملوا controller لكل واحد (٢٤ ticker لـ١٢
// صف) و`setState` كل فريم، والأغلفة بتفضل في الشجرة للأبد حتى بعد ما الحركة
// تخلص. على شاشة 1224×2720 بـ120Hz ده تهنيج أول فريمات فتح القايمة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/stagger_in.dart';
import 'package:messenger/theme/app_theme.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('بعد ما الحركة تخلص: مفيش AnimatedOpacity/AnimatedSlide',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      StaggerIn(index: 0, child: const Text('صف')),
    ));
    await tester.pumpAndSettle();

    expect(
      find.descendant(
        of: find.byType(StaggerIn),
        matching: find.byType(AnimatedOpacity),
      ),
      findsNothing,
      reason: 'AnimatedOpacity بيسيب controller شغّال وsetState كل فريم',
    );
    expect(
      find.descendant(
        of: find.byType(StaggerIn),
        matching: find.byType(AnimatedSlide),
      ),
      findsNothing,
    );
    final FadeTransition fade = tester.widget<FadeTransition>(
      find.descendant(
        of: find.byType(StaggerIn),
        matching: find.byType(FadeTransition),
      ),
    );
    expect(fade.opacity.value, 1.0, reason: 'الصف ما وصلش لظهور كامل');
    expect(find.text('صف'), findsOneWidget);
  });

  testWidgets('enabled: false = الصف يظهر فورًا من غير حركة',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(
      StaggerIn(index: 3, enabled: false, child: const Text('صف')),
    ));
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(StaggerIn),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
      reason: 'قايمة جاية من الكاش المفروض تفتح على طول',
    );
    expect(find.text('صف'), findsOneWidget);
  });
}
