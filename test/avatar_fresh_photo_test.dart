import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/features/common/user_avatar.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'avatar_fixtures.dart';
import 'fake_repository.dart';

/// صورة الشخص اللي بيحطّها لازم توصل.
///
/// العيب اللي التست ده بيقفله: المتجر كان بيعتبر «مفيش صورة» إجابة نهائية.
/// القيمة null كانت بتتحفظ على الجهاز، و`resolveUser` كانت بترجعها من غير
/// ما تسأل السيرفر تاني، و`UserAvatar` كانت بتتخطى السؤال لأن المتجر
/// «عارف». النتيجة: شخص بيحط صورة، والتطبيق يفضل يعرض الأيقونة الافتراضية
/// للأبد — حتى بعد إعادة التشغيل، لأن الـnull محفوظ.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    resetAvatars();
  });
  tearDown(resetAvatars);

  test('«مفيش صورة» مش إجابة نهائية: السؤال بيتكرر والصورة الجديدة بتوصل',
      () async {
    final FakeRepository repo = FakeRepository();
    final AvatarStore store = AvatarStore.forTest();
    store.start(repo);
    await store.hydrationDone;

    // أول مرة: الشخص مالوش صورة.
    expect(await store.resolveUser('u1'), isNull);
    expect(repo.calls.where((String c) => c == 'publicAvatarPath:u1').length, 1);

    // بعدين حط صورة.
    repo.avatars['u1'] = 'avatar/u1/new.jpg';

    expect(
      await store.resolveUser('u1'),
      'avatar/u1/new.jpg',
      reason: 'صورة الشخص الجديدة لازم توصل — قبل الإصلاح كانت بترجع null '
          'من الكاش للأبد',
    );
  });

  test('مسار معروف بيتقرا من الكاش من غير سؤال تاني', () async {
    final FakeRepository repo = FakeRepository();
    repo.avatars['u2'] = 'avatar/u2/a.jpg';
    final AvatarStore store = AvatarStore.forTest();
    store.start(repo);
    await store.hydrationDone;

    expect(await store.resolveUser('u2'), 'avatar/u2/a.jpg');
    expect(await store.resolveUser('u2'), 'avatar/u2/a.jpg');
    expect(
      repo.calls.where((String c) => c == 'publicAvatarPath:u2').length,
      1,
      reason: 'المسار المعروف مش محتاج نداء تاني',
    );
  });

  test('«مفيش صورة» ما بتتحفظش على الجهاز', () async {
    final AvatarStore first = AvatarStore.forTest();
    first.setUser('u3', 'avatar/u3/a.jpg');
    first.setUser('u4', null);
    await first.writesDone;

    // إقلاع جديد = عملية جديدة قرأت نفس التخزين.
    final AvatarStore second = AvatarStore.forTest();
    second.start(FakeRepository());
    await second.hydrationDone;

    expect(second.userPath('u3'), 'avatar/u3/a.jpg');
    expect(
      second.hasUser('u4'),
      isFalse,
      reason: '«مفيش صورة» محفوظة = التطبيق ما بيسألش السيرفر أبدًا بعد كده',
    );
  });
}
