import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';

import 'avatar_fixtures.dart';

Widget _wrap(Widget child, {bool dark = true}) => MaterialApp(
      theme: dark ? AppTheme.dark() : AppTheme.light(),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(resetAvatars);
  tearDown(resetAvatars);

  group('الحرف واللون', () {
    test('اسم من كلمة واحدة: حرف واحد', () {
      expect(avatarInitials('عبدالله'), 'ع');
    });

    test('الجروب: أول حرف من أول كلمتين', () {
      expect(avatarInitials('الشلة الكبيرة', max: 2), 'شك');
    });

    test('الجروب بكلمة واحدة: أول حرفين بعد «ال»', () {
      expect(avatarInitials('الشلة', max: 2), 'شل');
    });

    test('اسم من كلمة واحدة وحرفين مطلوبين: أول حرفين', () {
      expect(avatarInitials('سارة', max: 2), 'سا');
    });

    test('اسم فاضي: علامة استفهام', () {
      expect(avatarInitials('   '), '؟');
    });

    test('نفس الاسم = نفس اللون دايمًا', () {
      final a = avatarColorFor('سارة');
      final b = avatarColorFor('سارة');
      final c = avatarColorFor('  سارة ');
      expect(a, b);
      expect(a, c);
    });

    test('أسماء مختلفة بتاخد ألوان مختلفة', () {
      final colors = <Color>{
        avatarColorFor('سارة'),
        avatarColorFor('منى'),
        avatarColorFor('باسم'),
        avatarColorFor('عمر'),
        avatarColorFor('نور'),
        avatarColorFor('كريم'),
      };
      expect(colors.length, greaterThan(1));
    });
  });

  group('الصورة الافتراضية', () {
    testWidgets('شخص بلا صورة: دايرة بحرف الاسم الأول', (tester) async {
      await tester.pumpWidget(_wrap(
        const UserAvatar(name: 'سارة', uid: 'friend', radius: 26),
      ));
      await tester.pumpAndSettle();

      expect(find.text('س'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsNothing);
    });

    testWidgets('جروب بلا صورة: حرفين من الاسم بلون مشتق منه',
        (tester) async {
      await tester.pumpWidget(_wrap(
        const UserAvatar(name: 'الشلة', isGroup: true, radius: 26),
      ));
      await tester.pumpAndSettle();

      expect(find.text('شل'), findsOneWidget);
      expect(find.byIcon(Icons.groups), findsNothing);
    });

    testWidgets('صورة موجودة: بتتعرض الصورة بدل الأيقونة', (tester) async {
      useLocalAvatarFiles();
      await preloadAvatarImages(tester);
      await tester.pumpWidget(_wrap(
        const UserAvatar(
          name: 'سارة',
          uid: 'friend',
          path: avatarWoman1,
          radius: 26,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsOneWidget);
      expect(find.byIcon(Icons.person), findsNothing);
    });

    testWidgets('التحميل فشل: بترجع دايرة الحرف (مفيش دايرة فاضية)',
        (tester) async {
      // كل تحميل بيرجع فاضي = نفس فشل التحميل على الجهاز
      MediaCache.debugResolver = (_, __) async => null;
      await tester.pumpWidget(_wrap(
        const UserAvatar(
          name: 'سارة',
          uid: 'friend',
          path: 'avatar/x/not-there.png',
          radius: 26,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.text('س'), findsOneWidget);
      expect(find.byType(Image), findsNothing);
    });
  });

  testWidgets('تغيير الصورة من الحساب التاني بيوصل للودجت فورًا',
      (tester) async {
    useLocalAvatarFiles();
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_wrap(
      const UserAvatar(name: 'سارة', uid: 'friend', radius: 26),
    ));
    await tester.pumpAndSettle();
    expect(find.text('س'), findsOneWidget);

    // ده اللي بيحصل لما صاحب الصورة يرفع صورة والـ realtime يوصل
    AvatarStore.instance.setUser('friend', avatarWoman2);
    await tester.pumpAndSettle();

    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('حذف الصورة بيرجّع الأيقونة الافتراضية', (tester) async {
    useLocalAvatarFiles();
    await preloadAvatarImages(tester);
    await tester.pumpWidget(_wrap(
      const UserAvatar(
        name: 'سارة',
        uid: 'friend',
        path: avatarWoman1,
        radius: 26,
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);

    AvatarStore.instance.setUser('friend', null);
    await tester.pumpAndSettle();

    expect(find.text('س'), findsOneWidget);
    expect(find.byType(Image), findsNothing);
  });

  group('قيمة مش مسار تخزين', () {
    test('لينك http أو خدمة صور بديلة = مفيش صورة', () {
      expect(isStorageAvatarPath('https://placehold.co/512?text=AVATAR'), isFalse);
      expect(isStorageAvatarPath('http://example.com/a.png'), isFalse);
      expect(isStorageAvatarPath('avatar/1111-2222/x.jpg'), isTrue);
      expect(isStorageAvatarPath('chat/c1/uid/p.png'), isTrue);
      expect(isStorageAvatarPath(''), isFalse);
      expect(isStorageAvatarPath(null), isFalse);
    });

    testWidgets('لينك صورة بديلة مخزّن بالغلط: بيعرض حرف الاسم مش الصورة',
        (tester) async {
      await tester.pumpWidget(_wrap(
        const UserAvatar(
          name: 'سارة',
          uid: 'friend',
          path: 'https://placehold.co/512x512/ff0000/fff?text=AVATAR',
          radius: 26,
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(Image), findsNothing);
      expect(find.text('س'), findsOneWidget);
    });

    testWidgets('الافتراضي دايرة بحرف الاسم الأول', (tester) async {
      await tester.pumpWidget(_wrap(
        const UserAvatar(name: 'باسم', uid: 'omar', radius: 26),
      ));
      await tester.pumpAndSettle();

      expect(find.text('ب'), findsOneWidget);
      expect(find.byIcon(Icons.person), findsNothing);
    });
  });
}
