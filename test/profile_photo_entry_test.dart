// مسار تغيير صورة البروفايل: الصورة في هيدر الإعدادات بتفتح البروفايل
// (اللي فيه تغيير الصورة)، والاسم/@اليوزرنيم تحت لسه بيفتحوا شاشة الحساب.
//
// قبل الإصلاح: `ProfileScreen` كانت موجودة ومش بتتبني من أي مكان في `lib/`،
// فمكانش فيه أي طريق في التطبيق كله لتغيير الصورة.
//
// flutter test test/profile_photo_entry_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/design/widgets/avatar_edit_badge.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/features/settings/account_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

void main() {
  const AppUser me = AppUser(
    id: 'me',
    username: 'abdullah',
    displayName: 'عبدالله',
    onboarded: true,
  );

  Future<void> pumpSettings(WidgetTester tester) async {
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
  }

  testWidgets('صورة الهيدر عليها شارة كاميرا وبتفتح البروفايل', (tester) async {
    await pumpSettings(tester);

    expect(find.byType(AvatarEditBadge), findsOneWidget,
        reason: 'شارة الكاميرا على صورة الهيدر');
    expect(find.byType(UserAvatar), findsOneWidget,
        reason: 'أفاتار واحد في الهيدر');

    await tester.tap(find.byType(UserAvatar));
    await tester.pumpAndSettle();

    expect(find.byType(ProfileScreen), findsOneWidget,
        reason: 'ضغطة الصورة بتوصل لشاشة تغيير الصورة');
    expect(find.byType(AccountSettingsScreen), findsNothing,
        reason: 'ضغطة الصورة مش بتفتح شاشة الحساب');
  });

  testWidgets('الاسم لسه بيفتح شاشة الحساب', (tester) async {
    await pumpSettings(tester);

    await tester.tap(find.text('عبدالله'));
    await tester.pumpAndSettle();

    expect(find.byType(AccountSettingsScreen), findsOneWidget,
        reason: 'ضغطة الاسم بتفتح الحساب زي قبل كده');
  });
}
