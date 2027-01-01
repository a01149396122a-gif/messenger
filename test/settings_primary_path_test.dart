// المسار الأساسي للإعدادات: صف «تسجيل الخروج» موصول ويسأل قبل ما يخرج،
// ومقفول لما الإعدادات بتفتح من غير onSignOut.
//
// flutter test test/settings_primary_path_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  const AppUser me = AppUser(
    id: 'me',
    username: 'abdullah',
    displayName: 'عبدالله',
    onboarded: true,
  );

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> pump(WidgetTester tester,
      {Future<void> Function()? onSignOut}) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SettingsScreen(
        repository: FakeRepository(me: me),
        auth: AuthService(),
        me: me,
        onSignOut: onSignOut,
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('الخروج موصول: الصف بيفتح تأكيد قبل ما يخرج',
      (WidgetTester tester) async {
    int signOuts = 0;
    await pump(tester, onSignOut: () async => signOuts++);

    await tester.scrollUntilVisible(find.text('تسجيل الخروج'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();

    expect(find.text('اخرج'), findsOneWidget, reason: 'الحوار بيسأل الأول');
    expect(signOuts, 0, reason: 'مفيش خروج قبل التأكيد');

    await tester.tap(find.text('اخرج'));
    await tester.pumpAndSettle();
    expect(signOuts, 1, reason: 'الخروج بيحصل بعد التأكيد');
  });

  testWidgets('من غير onSignOut الصف مقفول', (WidgetTester tester) async {
    await pump(tester);
    await tester.scrollUntilVisible(find.text('تسجيل الخروج'), 200,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.text('تسجيل الخروج'));
    await tester.pumpAndSettle();
    expect(find.text('اخرج'), findsNothing, reason: 'مفيش حوار لصف مقفول');
  });
}
