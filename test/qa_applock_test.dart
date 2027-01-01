import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/features/lock/app_lock_gate.dart';
import 'package:messenger/features/lock/lock_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// (أ) الأمان وقفل التطبيق بعمق.
///
/// اللي بيتأكد هنا: القفل بيقفل فعلًا لما تسيب التطبيق أكتر من فترة السماح،
/// ومابيقفلش لو رجعت قبلها، والرقم الغلط مابيفتحش، والمحاولات المتكررة
/// بتعمل تهدئة، والحساب التاني على نفس الجهاز مابيتحبسش ورا رقم مش بتاعه،
/// وشاشة القفل بتغطي المحتوى فعلًا.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppLockService.instance.resetForTest();
    // الحساب الحقيقي (PBKDF2 في isolate) مش بيخلص جوه zone التست
    // (app_lock_service.dart: _hashPinAsync) — بنحقن حساب رخيص وحتمي.
    AppLockService.instance.hashOverride =
        (String pin, List<int> salt, int iterations) async =>
            <int>[...pin.codeUnits, ...salt];
  });

  tearDown(() async {
    await AppLockService.instance.resetForTest();
  });

  test('الرجوع قبل فترة السماح مابيقفلش', () async {
    final lock = AppLockService.instance;
    await lock.setGrace(const Duration(minutes: 5));
    await lock.enableWithPin('1234');
    lock.locked.value = false;

    lock.didPause();
    lock.didResume();
    expect(lock.isLocked, isFalse,
        reason: 'رجعت على طول، مفيش داعي تسألني الرقم');
  });

  test('الرجوع بعد فترة السماح بيقفل', () async {
    final lock = AppLockService.instance;
    await lock.setGrace(Duration.zero);
    await lock.enableWithPin('1234');
    lock.locked.value = false;

    lock.didPause();
    lock.didResume();
    expect(lock.isLocked, isTrue,
        reason: 'فترة السماح صفر = يقفل أول ما تسيب التطبيق');
  });

  test('القفل المطفي مابيقفلش أبدًا', () async {
    final lock = AppLockService.instance;
    await lock.setGrace(Duration.zero);
    lock.didPause();
    lock.didResume();
    expect(lock.isLocked, isFalse);
  });

  test('الرقم الغلط بيسيب القفل، والصحيح بيفتح', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = true;

    expect((await lock.unlockWithPin('0000')).status, UnlockStatus.wrongPin);
    expect(lock.isLocked, isTrue);
    expect((await lock.unlockWithPin('1234')).isSuccess, isTrue);
    expect(lock.isLocked, isFalse);
  });

  test('محاولات غلط متكررة بتعمل تهدئة', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = true;

    UnlockStatus last = UnlockStatus.wrongPin;
    for (var i = 0; i < 8; i++) {
      last = (await lock.unlockWithPin('0000')).status;
      if (last == UnlockStatus.cooldown) break;
    }
    expect(last, UnlockStatus.cooldown,
        reason: 'بعد كذا محاولة غلط لازم يهدّي بدل ما يسمح بتخمين مفتوح');
    expect(lock.isLocked, isTrue);
  });

  test('تغيير الرقم السري بيغيّر اللي بيفتح', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    await lock.changePin('5678');
    lock.locked.value = true;

    expect((await lock.unlockWithPin('1234')).status, UnlockStatus.wrongPin);
    expect((await lock.unlockWithPin('5678')).isSuccess, isTrue);
  });

  test('من غير بصمة متسجلة، البصمة بترجع unavailable', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = true;
    final result = await lock.unlockWithBiometrics();
    expect(result.status, anyOf(UnlockStatus.unavailable, UnlockStatus.cancelled),
        reason: 'مفيش بصمة على الجهاز — مابيعدّيش الفتح');
    expect(lock.isLocked, isTrue);
  });

  test('حساب تاني على نفس الجهاز مابيتحبسش ورا رقم الحساب القديم', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    await lock.bindAccount('user-a');
    expect(lock.enabled.value, isTrue);

    await lock.bindAccount('user-b');
    expect(lock.enabled.value, isFalse,
        reason: 'القفل بتاع حساب تاني مايتطلبش رقم مش بتاع اللي داخل');
  });

  test('الإقلاع بيفتح التطبيق مقفول لو القفل مفعّل', () async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = false;
    await lock.resetForTestKeepPrefs();

    await lock.load();
    expect(lock.enabled.value, isTrue);
    expect(lock.locked.value, isTrue,
        reason: 'قتل التطبيق وفتحه تاني مش بيفتح القفل');
  });

  testWidgets('البوابة بتغطي المحتوى بشاشة القفل', (tester) async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = true;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const AppLockGate(
        child: Scaffold(body: Center(child: Text('محتوى سري'))),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.byType(AppLockScreen), findsOneWidget);
    // لوحة الأرقام وزرار الدخول = القفل شغال ومستني الرقم.
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.text('٩'), findsOneWidget);
    // المحتوى بيفضل في الشجرة (عشان حالته وسكروله يفضلوا) بس متغطي
    // ومتشال من قارئ الشاشة — ده اللي بيمنع إن حد يقراه والتطبيق مقفول.
    final ExcludeSemantics excluded =
        tester.widget<ExcludeSemantics>(find.byType(ExcludeSemantics).first);
    expect(excluded.excluding, isTrue,
        reason: 'محتوى التطبيق لازم يتشال من قارئ الشاشة والقفل شغال');
  });

  testWidgets('رقم غلط في شاشة القفل بيقول إن القفل فضل شغال', (tester) async {
    final lock = AppLockService.instance;
    await lock.enableWithPin('1234');
    lock.locked.value = true;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const AppLockGate(child: Scaffold(body: Text('محتوى'))),
    ));
    await tester.pumpAndSettle();

    // بنكتب ٤ أرقام غلط من لوحة الأرقام (الأرقام معروضة عربي-هندي).
    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('٩').last);
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(find.textContaining('الرقم غلط'), findsOneWidget,
        reason: 'الغلط لازم يبان للمستخدم والقفل يفضل شغال');
    expect(lock.isLocked, isTrue);
  });
}
