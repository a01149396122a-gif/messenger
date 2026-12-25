import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// مسارات صور البروفايل لازم تفضل معروفة بعد reload.
///
/// قبل الإصلاح: [AvatarStore] كان في الذاكرة بس. بعد reload كل أفاتار كان
/// بيستنى `resolveUser` (نداء شبكة لكل شخص) قبل ما يقرا الصورة من كاش
/// القرص — ٦–٨ ثواني أيقونة رمادية على كل صف في القايمة.
///
/// flutter test test/avatar_store_persistence_test.dart

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('المسارات بتفضل بعد إقلاع جديد من غير أي نداء شبكة', () async {
    final AvatarStore first = AvatarStore.forTest();
    first.setUser('u1', 'avatar/u1/a.jpg');
    first.setChat('c1', 'chat/c1/b.jpg');
    await first.writesDone;

    // إقلاع جديد = عملية جديدة قرأت نفس التخزين (reload).
    final FakeRepository repo = FakeRepository();
    final AvatarStore second = AvatarStore.forTest();
    second.start(repo);
    await second.hydrationDone;

    expect(second.userPath('u1'), 'avatar/u1/a.jpg');
    expect(second.hasUser('u1'), isTrue);
    expect(second.chatPath('c1'), 'chat/c1/b.jpg');
    expect(
      repo.calls.where((String c) => c.startsWith('publicAvatarPath')),
      isEmpty,
      reason: 'الصورة من الكاش المحفوظ، مش من الشبكة',
    );
  });

  test('اللي اتعلم من الشبكة بيتحفظ كمان', () async {
    final FakeRepository repo = FakeRepository();
    repo.avatars['u2'] = 'avatar/u2/c.jpg';
    final AvatarStore first = AvatarStore.forTest();
    first.start(repo);
    await first.hydrationDone;

    expect(await first.resolveUser('u2'), 'avatar/u2/c.jpg');
    await first.writesDone;

    final AvatarStore second = AvatarStore.forTest();
    second.start(FakeRepository());
    await second.hydrationDone;

    expect(second.userPath('u2'), 'avatar/u2/c.jpg');
  });

  test('الخروج بيمسح المحفوظ: الحساب التاني ما يورثش صور الأول', () async {
    final AvatarStore first = AvatarStore.forTest();
    first.setUser('u1', 'avatar/u1/a.jpg');
    await first.writesDone;

    first.stop();
    await first.writesDone;

    final AvatarStore second = AvatarStore.forTest();
    second.start(FakeRepository());
    await second.hydrationDone;

    expect(second.userPath('u1'), isNull);
    expect(second.hasUser('u1'), isFalse);
  });
}
