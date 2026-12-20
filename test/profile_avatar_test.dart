import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/data/models/app_user.dart';
import 'package:messenger/features/profile/profile_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

Widget _app(FakeRepository repo) => MaterialApp(
      theme: AppTheme.dark(),
      home: ProfileScreen(
        repository: repo,
        auth: AuthService(),
        me: repo.me,
      ),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
  });
  tearDown(resetAvatars);

  testWidgets('من غير صورة: أيقونة الشخص، والقايمة فيها معرض وكاميرا بس',
      (tester) async {
    final repo = FakeRepository();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.person), findsWidgets);

    await tester.tap(find.byIcon(Icons.person).first);
    await tester.pumpAndSettle();

    expect(find.text('من المعرض'), findsOneWidget);
    expect(find.text('من الكاميرا'), findsOneWidget);
    expect(find.text('حذف الصورة'), findsNothing);
  });

  testWidgets('بعد خروج ودخول: الصورة بترجع لوحدها من السيرفر', (tester) async {
    useLocalAvatarFiles();
    await preloadAvatarImages(tester);
    // زي حساب دخل من جديد: me.avatarUrl فاضي، بس الصورة موجودة في
    // profiles_public. الشاشة لازم تجيبها لوحدها.
    final repo = FakeRepository();
    repo.avatars['me'] = avatarWoman2;
    AvatarStore.instance.stop();
    AvatarStore.instance.start(repo);

    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsWidgets);
    expect(
      repo.calls.where((c) => c.startsWith('publicAvatarPath')),
      isNotEmpty,
    );
  });

  testWidgets('مع صورة: بتتعرض، والحذف بيرجّع الافتراضي', (tester) async {
    useLocalAvatarFiles();
    await preloadAvatarImages(tester);
    final repo = FakeRepository(
      me: const AppUser(
        id: 'me',
        username: 'abdullah',
        displayName: 'عبدالله',
        avatarUrl: avatarMan1,
        onboarded: true,
      ),
    );
    // نفس الصورة موجودة في profiles_public كمان (السيرفر هو المرجع)
    repo.avatars['me'] = avatarMan1;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsWidgets);

    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('حذف الصورة'), findsOneWidget);

    await tester.tap(find.text('حذف الصورة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احذف'));
    await tester.pumpAndSettle();

    expect(repo.calls, contains('updateAvatarPath:null'));
    expect(repo.avatars['me'], isNull);
    expect(find.byIcon(Icons.person), findsWidgets);
  });
}
