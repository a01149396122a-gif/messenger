import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/calls/call_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// صف «المكالمات» في الإعدادات بيفتح شاشة المكالمات الحقيقية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('صف المكالمات موجود وبيفتح CallSettingsScreen', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const AppUser me = AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    );
    final FakeRepository repo = FakeRepository(me: me);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: me,
        onSignOut: () async {},
      ),
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('المكالمات'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('المكالمات'));
    await tester.pumpAndSettle();

    expect(find.byType(CallSettingsScreen), findsOneWidget,
        reason: 'الصف بيفتح شاشة المكالمات فعلًا');
  });
}
