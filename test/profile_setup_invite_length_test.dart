// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/auth/profile_setup_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_repository.dart';

void main() {
  testWidgets('كود الدعوة الأطول من ٨ حروف ما بيتقصّش في شاشة البروفايل',
      (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileSetupScreen(
        repository: FakeRepository(),
        authUser: User(
          id: 'me',
          appMetadata: const <String, dynamic>{},
          userMetadata: const <String, dynamic>{},
          aud: 'authenticated',
          createdAt: '2026-12-01T00:00:00Z',
        ),
        onCreated: () {},
      ),
    ));
    await tester.pumpAndSettle();

    // الترتيب: اسم المستخدم، كود الدعوة، الاسم الظاهر.
    await tester.enterText(find.byType(TextFormField).at(1), 'E2EANDROID1');
    await tester.pump();

    expect(find.text('E2EANDROID1'), findsOneWidget);
  });
}
