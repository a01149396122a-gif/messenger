import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('صف كود الدعوة اتشال من البروفايل', (tester) async {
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

    // الصف مش موجود خالص (قرار صاحب المشروع)، ومفيش نداء لإنشاء كود.
    expect(find.text('اعمل كود دعوة'), findsNothing);
    expect(find.text('كود يدخل بيه صاحبك'), findsNothing);
    expect(repo.calls.contains('createInvite'), isFalse);
    // باقي صفوف الإعدادات زي ما هي.
    expect(find.text('المظهر'), findsOneWidget);
    expect(find.text('تنسيق الوقت'), findsOneWidget);
  });

  testWidgets('ربط الرقم بيحوّله لبصمة قبل ما يتبعت', (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('رقم الموبايل'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).last, '01012345678');
    await tester.tap(find.text('اربط'));
    await tester.pumpAndSettle();

    expect(repo.calls.contains('setMyPhoneHash'), isTrue);
    // الرقم الخام مايتسجلش في أي نداء
    expect(repo.calls.any((c) => c.contains('01012345678')), isFalse);
  });
}
