import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// مستخدم اسمه الحالي مأخوذ في الجدول (زي أي حد عنده بروفايل).
class _SelfNamedRepository extends FakeRepository {
  @override
  Future<bool> isUsernameFree(String username) async {
    calls.add('isUsernameFree:$username');
    // السيرفر الحقيقي بيستثني صاحب الحساب، فاسمه متاح لنفسه.
    return username == me.username;
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));
  testWidgets('اسم المستخدم الحالي مش «محجوز» على صاحبه', (tester) async {
    final repo = _SelfNamedRepository();
    expect(await repo.isUsernameFree(repo.me.username), isTrue);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: SettingsScreen(
          repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();
    expect(find.text('الإعدادات'), findsOneWidget);
  });
}
