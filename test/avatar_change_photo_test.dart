// test-quality: يقارن حالة الصورة (مفيش/قديمة/جديدة) بعد استدعاء المنطق مباشرة — مفيش ضغط ولا تنقّل، بيقيس القرار مش الواجهة.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// صورة الشخص: ظهرت، واتغيّرت، واتشالت.
///
/// العيب اللي التستات دي بتقفله: المتجر كان بيعتبر اللي عرفه إجابة نهائية.
/// «مفيش صورة» كانت بتتحفظ على الجهاز وترجع للأبد، والمسار القديم كان
/// بيرجع من غير ما يتأكد، فالصورة اللي الشخص غيّرها ما كانتش توصل — لا في
/// الجلسة اللي بعدها ولا بعد إعادة تشغيل التطبيق.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  /// جلسة كاملة: متجر بيبدأ من التخزين المحفوظ زي ما التطبيق بيعمل بعد
  /// إعادة التشغيل.
  Future<AvatarStore> session(FakeRepository repo) async {
    final AvatarStore store = AvatarStore.forTest();
    store.start(repo);
    await store.hydrationDone;
    return store;
  }

  test('صورة ظهرت: اللي كان «مفيش صورة» بياخد الصورة الجديدة', () async {
    final FakeRepository repo = FakeRepository();
    final AvatarStore store = await session(repo);

    // أول مرة: الشخص مالوش صورة.
    expect(await store.resolveUser('u1'), isNull);
    expect(repo.calls.where((String c) => c == 'publicAvatarPath:u1').length, 1);

    // بعدين حط صورة.
    repo.avatars['u1'] = 'avatar/u1/new.jpg';
    expect(
      await store.resolveUser('u1'),
      'avatar/u1/new.jpg',
      reason: '«مفيش صورة» مش إجابة نهائية',
    );
  });

  test('صورة اتغيّرت: القديمة بتفضل معروضة والجديدة بتوصل بعد التحقق',
      () async {
    final FakeRepository repo = FakeRepository();
    repo.avatars['u2'] = 'avatar/u2/old.jpg';
    final AvatarStore first = await session(repo);
    expect(await first.resolveUser('u2'), 'avatar/u2/old.jpg');
    await first.writesDone;

    // التطبيق اتقفل، والشخص غيّر صورته وهو مقفول.
    repo.avatars['u2'] = 'avatar/u2/new.jpg';
    final AvatarStore second = await session(repo);
    expect(second.userPath('u2'), 'avatar/u2/old.jpg',
        reason: 'الجلسة بتبدأ بالمسار المحفوظ على الجهاز');
    final int before = second.version.value;

    // الرسمة الأولى: المسار المعروف فورًا، والتحقق في الخلفية.
    expect(await second.resolveUser('u2'), 'avatar/u2/old.jpg');
    await second.verificationsDone;

    expect(
      second.userPath('u2'),
      'avatar/u2/new.jpg',
      reason: 'المسار المحفوظ كان بيفضل للأبد من غير تحقق',
    );
    expect(second.version.value, greaterThan(before),
        reason: 'لازم نبضة عشان الصور اللي على الشاشة تعيد الرسم');
  });

  test('صورة اتشالت: المسار القديم بيتشال من المتجر ومن التخزين', () async {
    final FakeRepository repo = FakeRepository();
    repo.avatars['u3'] = 'avatar/u3/a.jpg';
    final AvatarStore first = await session(repo);
    expect(await first.resolveUser('u3'), 'avatar/u3/a.jpg');
    await first.writesDone;

    // الشخص شال صورته.
    repo.avatars.remove('u3');
    final AvatarStore second = await session(repo);
    final int before = second.version.value;

    expect(await second.resolveUser('u3'), 'avatar/u3/a.jpg');
    await second.verificationsDone;
    await second.writesDone;

    expect(second.userPath('u3'), isNull);
    expect(second.version.value, greaterThan(before));
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(
      prefs.getString('avatar_user_paths_v1')?.contains('avatar/u3/a.jpg'),
      isFalse,
      reason: 'المسار القديم ما يفضلش محفوظ عشان يرجع في الفتحة الجاية',
    );
  });

  test('الرجوع للمقدمة: اللي على الشاشة بيتحقق من السيرفر تاني', () async {
    final FakeRepository repo = FakeRepository();
    repo.avatars['u4'] = 'avatar/u4/old.jpg';
    final AvatarStore store = await session(repo);
    expect(await store.resolveUser('u4'), 'avatar/u4/old.jpg');

    // الشخص غيّر صورته والتطبيق في الخلفية.
    repo.avatars['u4'] = 'avatar/u4/new.jpg';
    store.refreshOnResume();

    expect(await store.resolveUser('u4'), 'avatar/u4/old.jpg');
    await store.verificationsDone;
    expect(store.userPath('u4'), 'avatar/u4/new.jpg');
  });
}
