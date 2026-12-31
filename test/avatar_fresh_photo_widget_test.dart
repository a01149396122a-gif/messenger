import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

/// الودجت: «المتجر شايف مفيش صورة» ما يمنعش السؤال، والقرار للسيرفر.
///
/// منفصل عن تستات المتجر عن قصد: الاختبارين دول بيمسّوا `AvatarStore.instance`
/// (النسخة اللي الشاشات شايفاها)، وخلطهم مع نسخ `forTest` بيسيب اشتراكات
/// مفتوحة على ريبو وهمي.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MediaCache.debugResolver = null;
  });
  tearDown(() => MediaCache.debugResolver = null);

  testWidgets('المتجر شايف «مفيش صورة»: الودجت بيسأل السيرفر ويجيب الجديدة',
      (tester) async {
    // كاش الميديا بيقرا من ملفات الاختبار: من غير كده الودجت بيحاول
    // ينزّل من الشبكة في اختبار مفيهوش شبكة.
    useLocalAvatarFiles();
    final FakeRepository repo = FakeRepository();
    // المتجر عنده صورة قديمة اتشالت، والسيرفر عنده الصورة الجديدة.
    AvatarStore.instance.setUser(
      '22222222-2222-2222-2222-222222222222',
      null,
    );
    repo.avatars['22222222-2222-2222-2222-222222222222'] = avatarWoman1;
    AvatarStore.instance.start(repo);
    await AvatarStore.instance.hydrationDone;

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: UserAvatar(
              name: 'سارة',
              uid: '22222222-2222-2222-2222-222222222222',
              radius: 26,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      repo.calls.where((String c) => c.startsWith('publicAvatarPath')).isNotEmpty,
      isTrue,
      reason: 'قيمة null في المتجر ما تمنعش السؤال',
    );
    expect(
      AvatarStore.instance.userPath('22222222-2222-2222-2222-222222222222'),
      avatarWoman1,
    );
  });

  testWidgets('الصورة المحذوفة ما بترجعش من مسار الشاشة القديم', (tester) async {
    // السيرفر قال «مفيش صورة» (الشخص حذفها)، والشاشة لسه معاها المسار
    // القديم. القرار للسيرفر، فالأيقونة الافتراضية هي اللي تظهر.
    resetAvatars();
    useLocalAvatarFiles();
    final FakeRepository repo = FakeRepository();
    AvatarStore.instance.setUser('u5', null);
    AvatarStore.instance.start(repo);
    await AvatarStore.instance.hydrationDone;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: const Scaffold(
          body: Center(
            child: UserAvatar(
              name: 'سارة',
              uid: 'u5',
              path: 'avatar/u5/old.jpg',
              radius: 26,
            ),
          ),
        ),
      ),
    );
    // pump بس: pumpAndSettle بيستنى إطارات ما بتيجي، والاختبار مش محتاجها.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byIcon(Icons.person), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });
}
