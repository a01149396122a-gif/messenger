import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// تغيير اسم المستخدم من البروفايل: الفتح، الحفظ، رفض الصيغة، وقاعدة
/// الأسبوعين.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<void> pumpProfile(WidgetTester tester, FakeRepository repo) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
  }

  Future<void> openDialog(WidgetTester tester) async {
    await tester.tap(find.text('اسم المستخدم'));
    await tester.pumpAndSettle();
  }

  testWidgets('صف اسم المستخدم بيفتح حوار التغيير', (tester) async {
    final repo = FakeRepository();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    expect(repo.calls.contains('usernameChangedAt'), isTrue);
    expect(find.text('حفظ'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
  });

  testWidgets('الاسم الجديد بيتغيّر على السيرفر وبيظهر في البروفايل',
      (tester) async {
    final repo = FakeRepository();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'abdullah_k2',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls.contains('changeUsername:abdullah_k2'), isTrue);
    expect(find.text('اسم المستخدم بقى @abdullah_k2'), findsOneWidget);
    expect(find.text('abdullah_k2'), findsOneWidget);
  });

  testWidgets('اسم قصير بيتقاله السبب ومش بيتبعت للسيرفر', (tester) async {
    final repo = FakeRepository();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'ab',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(find.textContaining('اسم المستخدم من ٣ لـ ٢٠ حرف'), findsOneWidget);
    expect(repo.calls.any((c) => c.startsWith('changeUsername:')), isFalse);
  });

  testWidgets('الحقل بيفلتر الحروف الغلط أثناء الكتابة', (tester) async {
    final repo = FakeRepository();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'WEB TEST!',
    );
    await tester.pumpAndSettle();

    // المسافة والعلامة اتشالوا، والحروف الكبيرة بتتحول صغيرة عند الحفظ.
    expect(find.text('WEBTEST'), findsOneWidget);
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(repo.calls.contains('changeUsername:webtest'), isTrue);
  });

  testWidgets('قبل الأسبوعين بيقول فاضل كام يوم ومفيش حفظ', (tester) async {
    final repo = FakeRepository()..usernameChangedAtValue = DateTime.now();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    expect(find.textContaining('باقي ١٤ يوم'), findsOneWidget);
    expect(find.text('حفظ'), findsNothing);
    expect(find.text('تمام'), findsOneWidget);
  });

  testWidgets('بعد الأسبوعين الحفظ شغال', (tester) async {
    final repo = FakeRepository()
      ..usernameChangedAtValue =
          DateTime.now().subtract(const Duration(days: 15));
    await pumpProfile(tester, repo);
    await openDialog(tester);

    expect(find.text('حفظ'), findsOneWidget);
    expect(find.textContaining('باقي'), findsNothing);
  });

  testWidgets('كتابة نفس الاسم الحالي بتقفل الحوار من غير نداء', (tester) async {
    final repo = FakeRepository();
    await pumpProfile(tester, repo);
    await openDialog(tester);

    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();

    expect(repo.calls.any((c) => c.startsWith('changeUsername:')), isFalse);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
