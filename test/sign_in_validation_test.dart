import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/auth/sign_in_screen.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  testWidgets('خطأ الحقل بيختفي أول ما يبقى صالح', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: SignInScreen(auth: AuthService()),
    ));
    await tester.pumpAndSettle();
    expect(find.text('اكتب الإيميل'), findsNothing);
    await tester.tap(find.text('دخول').last);
    await tester.pumpAndSettle();
    expect(find.text('اكتب الإيميل'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'a@b.co');
    await tester.pumpAndSettle();
    expect(find.text('اكتب الإيميل'), findsNothing);
  });
}
