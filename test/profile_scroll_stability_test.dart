import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// سكرول «بروفايلك» ما يتنطّش: الموضع اللي المستخدم وصله بيفضل هو هو
/// مهما حصل rebuild تحته.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  double offsetOf(WidgetTester tester) => tester
      .state<ScrollableState>(find.byType(Scrollable).first)
      .position
      .pixels;

  /// الشاشة جوه هيكل بيتغيّر نوعه — نفس اللي بيحصل لما حاجة فوق الشاشة
  /// تعيد بناء نفسها بنوع تاني: عنصر الـScrollable بيتهد وبيتبني من جديد.
  Widget host(Widget child, {required bool wrapper}) => wrapper
      ? SizedBox.expand(child: child)
      : ColoredBox(color: Colors.transparent, child: child);

  testWidgets('الـrebuild اللي بيعيد بناء القايمة ما بيرجّعش السكرول لفوق',
      (tester) async {
    final repo = FakeRepository();
    Widget app({required bool wrapper}) => MaterialApp(
          theme: AppTheme.dark(),
          home: host(
            ProfileScreen(
              repository: repo,
              auth: AuthService(),
              me: repo.me,
            ),
            wrapper: wrapper,
          ),
        );

    await tester.pumpWidget(app(wrapper: false));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
    final scrolled = offsetOf(tester);
    expect(scrolled, greaterThan(100));

    // rebuild بنوع تاني فوق القايمة: عنصر السكرول بيتبني من جديد.
    await tester.pumpWidget(app(wrapper: true));
    await tester.pumpAndSettle();

    expect(offsetOf(tester), scrolled);
  });

  testWidgets('إعادة بناء بعد ما التحميلات غير المتزامنة توصل ما بتغيّرش الموضع',
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView), const Offset(0, -280));
    await tester.pumpAndSettle();
    final scrolled = offsetOf(tester);

    // setState اللي جاي من _loadCacheSize / myPhoneLinked بعد أول فريم.
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    expect(offsetOf(tester), scrolled);
  });
}
