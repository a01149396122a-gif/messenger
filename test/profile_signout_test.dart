import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// زر «تسجيل خروج» في البروفايل: لازم يفتح ديالوج التأكيد.
///
/// الفحص على البناء المنشور قال إن الزرار مش بيستجيب (8 ضغطات ومفيش رد)
/// بينما صفوف تانية على نفس الشاشة شغالة. الاختبار ده بيثبت/بينفي إن
/// المسار نفسه سليم في الكود.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('زر تسجيل خروج بيفتح ديالوج التأكيد', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();

    // الزرار آخر الشاشة، والقايمة بتبني اللي ظاهر بس — لازم نسكرول له.
    await tester.scrollUntilVisible(
      find.text('تسجيل خروج'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('تسجيل خروج'));
    await tester.pumpAndSettle();

    expect(find.text('امسح كاش الصور والفويس من الجهاز'), findsOneWidget);
    expect(find.text('خروج'), findsOneWidget);
  });
}
