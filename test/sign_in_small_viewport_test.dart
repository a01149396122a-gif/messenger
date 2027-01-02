import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// شاشة إنشاء الحساب على الشاشات القصيرة: الفورم أطول من الشاشة، ولازم
/// يوصل لزرار «إنشاء حساب» وسطر الموافقة بالتمرير — بالماوس على الويب
/// وبالصباع على الموبايل، ومع الكيبورد مفتوح كمان.
class _FakeAuth extends AuthService {
  @override
  User? get currentUser => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openSignUp(
    WidgetTester tester, {
    required Size size,
    double keyboard = 0,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SignInScreen(auth: _FakeAuth()),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء حساب').first);
    await tester.pumpAndSettle();
    if (keyboard > 0) {
      tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
      await tester.pumpAndSettle();
    }
  }

  Finder submitButton() =>
      find.widgetWithText(FilledButton, 'إنشاء حساب').first;

  ScrollPosition position(WidgetTester tester) =>
      tester.state<ScrollableState>(find.byType(Scrollable).first).position;

  testWidgets('١٢٨٠×٧٢٠: الزرار ثابت في آخر الشاشة والمحتوى بيتمرّر',
      (WidgetTester tester) async {
    await openSignUp(tester, size: const Size(1280, 720));

    expect(tester.takeException(), isNull, reason: 'مفيش overflow');

    // الزرار بقى ثابت في آخر الشاشة (زي واتساب): ظاهر من غير تمرير.
    final Rect before = tester.getRect(submitButton());
    expect(before.bottom, lessThanOrEqualTo(720),
        reason: 'الزرار الثابت لازم يبقى جوه الشاشة من غير تمرير');
    expect(before.top, greaterThanOrEqualTo(0));

    // والمحتوى نفسه أطول من المساحة المتاحة، فبيتمرّر عادي.
    expect(position(tester).maxScrollExtent, greaterThan(0),
        reason: 'المحتوى أطول من الشاشة، فلازم يكون فيه تمرير');

    // التمرير بيوصّل لسطر الموافقة القانوني، والزرار مايتحركش.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('قواعد الاستخدام'), findsWidgets,
        reason: 'سطر الموافقة بيوصل له بالتمرير');
    final Rect after = tester.getRect(submitButton());
    expect(after.bottom, lessThanOrEqualTo(720),
        reason: 'الزرار بيفضل ثابت بعد التمرير');
    expect(after.top, closeTo(before.top, 1),
        reason: 'الزرار مش بيتمرّر مع المحتوى');
  });

  testWidgets('٣٦٠×٦٤٠: نفس الحكاية على الموبايل',
      (WidgetTester tester) async {
    await openSignUp(tester, size: const Size(360, 640));

    expect(tester.takeException(), isNull);
    expect(position(tester).maxScrollExtent, greaterThan(0));

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    final Rect button = tester.getRect(submitButton());
    expect(button.bottom, lessThanOrEqualTo(640));
    expect(button.top, greaterThanOrEqualTo(0));
  });

  testWidgets('٣٦٠×٦٤٠ مع كيبورد مفتوح: الزرار بيتبقى فوق الكيبورد',
      (WidgetTester tester) async {
    await openSignUp(tester, size: const Size(360, 640), keyboard: 300);

    expect(tester.takeException(), isNull);
    expect(position(tester).maxScrollExtent, greaterThan(0),
        reason: 'الكيبورد بيقصّر المساحة، فالتمرير لازم يفضل شغال');

    await tester.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await tester.pumpAndSettle();
    final Rect button = tester.getRect(submitButton());
    expect(button.bottom, lessThanOrEqualTo(640 - 300),
        reason: 'الزرار لازم يبقى فوق الكيبورد مش وراه');
  });
}
