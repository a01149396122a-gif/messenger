import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLockService lock = AppLockService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await lock.resetForTest();
    // الحساب الحقيقي (PBKDF2 في isolate) مش بيخلص جوه zone التست
    // (app_lock_service.dart: _hashPinAsync) — بنحقن حساب رخيص وحتمي،
    // ومنطق القفل الحقيقي هو اللي بيتقاس.
    lock.hashOverride = (String pin, List<int> salt, int iterations) async =>
        <int>[...pin.codeUnits, ...salt];
    await lock.load();
  });

  test('من غير رقم سري القفل مش متفعّل والتطبيق مفتوح', () {
    expect(lock.enabled.value, isFalse);
    expect(lock.isLocked, isFalse);
  });

  test('الرقم السري بيتحفظ هاش: الرقم نفسه مش موجود في التخزين', () async {
    await lock.enableWithPin('4821');
    expect(lock.enabled.value, isTrue);
    expect(lock.isLocked, isFalse, reason: 'المستخدم لسه مسجّل الرقم دلوقتي');

    final prefs = await SharedPreferences.getInstance();
    final stored = prefs
        .getKeys()
        .map((key) => prefs.get(key).toString())
        .join('|');
    expect(stored.contains('4821'), isFalse);
  });

  test('الرقم الغلط ما بيفتحش، والصح بيفتح', () async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    expect(lock.isLocked, isTrue);

    final wrong = await lock.unlockWithPin('1111');
    expect(wrong.isSuccess, isFalse);
    expect(wrong.status, UnlockStatus.wrongPin);
    expect(lock.isLocked, isTrue);

    final right = await lock.unlockWithPin('4821');
    expect(right.isSuccess, isTrue);
    expect(lock.isLocked, isFalse);
  });

  test('القفل بيعيش بعد قتل التطبيق: الحالة بتتقرا من التخزين مقفولة', () async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    expect(lock.isLocked, isTrue);

    // إعادة تشغيل: نفس التخزين، خدمة جديدة.
    await lock.resetForTestKeepPrefs();
    await lock.load();
    expect(lock.enabled.value, isTrue);
    expect(lock.isLocked, isTrue);
  });

  test('فترة السماح: رجوع سريع ما بيقفلش، ورجوع بعد الفترة بيقفل', () async {
    await lock.enableWithPin('4821');
    await lock.setGrace(const Duration(minutes: 5));
    expect(lock.isLocked, isFalse);

    lock.didPause();
    lock.didResume();
    expect(lock.isLocked, isFalse, reason: 'رجوع في نفس اللحظة');

    await lock.setGrace(Duration.zero);
    lock.didPause();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    lock.didResume();
    expect(lock.isLocked, isTrue);
  });

  test('بعد ٥ محاولات غلط بيدخل فترة انتظار', () async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    for (var i = 0; i < AppLockService.freeAttempts; i++) {
      await lock.unlockWithPin('0000');
    }
    final blocked = await lock.unlockWithPin('4821');
    expect(blocked.status, UnlockStatus.cooldown);
    expect(blocked.waitSeconds, greaterThan(0));
    expect(lock.isLocked, isTrue, reason: 'الرقم الصح ما بيفتحش وقت الانتظار');
  });

  test('الاسترجاع بكلمة سر الحساب بيفتح من غير ما يمسح الرقم السري', () async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await lock.unlockAfterReauth();
    expect(lock.isLocked, isFalse);
    expect(lock.enabled.value, isTrue);
    expect(await lock.verifyPin('4821'), isTrue);
  });

  test('إطفاء القفل بيمسح الهاش', () async {
    await lock.enableWithPin('4821');
    await lock.disableLock();
    expect(lock.enabled.value, isFalse);
    expect(lock.hasPin, isFalse);
    expect(await lock.verifyPin('4821'), isFalse);
  });

  test('التصفير بيرجّع حساب الـPIN الحقيقي (مفيش حقن بيفضل مسجّل)', () async {
    // الحارس ده ضد أخطر غلطة ممكنة في الـseam: لو `hashOverride` فضل
    // مسجّل، الإنتاج بيحسب رقم سري ضعيف ومحدش هيلاحظ. `resetForTest`
    // لازم يمسحه زي `biometricOverride`.
    lock.hashOverride = (String pin, List<int> salt, int iterations) async =>
        <int>[0];
    expect(lock.hashOverride, isNotNull);
    await lock.resetForTest();
    expect(lock.hashOverride, isNull,
        reason: 'حقن حساب الـPIN فضل مسجّل بعد التصفير');
  });

  group('نص الإشعار', () {
    test('افتراضيًا: مفيش نص، رسالة جديدة بس', () {
      expect(
        NotificationService.visibleBody('كلام خاص',
            previewEnabled: false, locked: false),
        'رسالة جديدة',
      );
    });

    test('لو المعاينة مفعّلة والتطبيق مقفول: النص مخفي', () {
      expect(
        NotificationService.visibleBody('كلام خاص',
            previewEnabled: true, locked: true),
        'رسالة جديدة',
      );
    });

    test('لو المعاينة مفعّلة والتطبيق مفتوح: النص بيبان', () {
      expect(
        NotificationService.visibleBody('كلام خاص',
            previewEnabled: true, locked: false),
        'كلام خاص',
      );
    });
  });
}
