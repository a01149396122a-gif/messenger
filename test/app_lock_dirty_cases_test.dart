import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/features/lock/lock_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حالات القفل «القذرة»: بصمة اتشالت من الجهاز، المستخدم لغى البصمة مرة،
/// جهاز/حساب اتغير، ونسيان الرقم السري.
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

  Future<void> pumpLock(WidgetTester tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: AppLockScreen(),
      ),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('المستخدم لغى البصمة: الزرار بيفضل شغال ويجرّب تاني',
      (tester) async {
    await lock.enableWithPin('4821');
    await lock.setBiometricEnabled(true);
    lock.biometricAvailable.value = true;

    var attempts = 0;
    lock.biometricOverride = () async {
      attempts++;
      return false; // المستخدم لغى نافذة البصمة
    };

    lock.lockNow();
    await pumpLock(tester);
    // النداء التلقائي أول ما الشاشة تفتح
    expect(attempts, 1);

    final button = find.widgetWithText(TextButton, 'افتح بالبصمة');
    expect(button, findsOneWidget);

    await tester.tap(button);
    await tester.pumpAndSettle();
    // قبل الإصلاح: المحاولة التانية مكانتش بتحصل خالص والزرار ميت.
    expect(attempts, 2);
    expect(lock.isLocked, isTrue);
  });

  testWidgets('البصمة بقت مش متاحة على الجهاز: الرقم السري لسه بيفتح',
      (tester) async {
    await lock.enableWithPin('4821');
    await lock.setBiometricEnabled(true);
    // بصمة متسجلة في الإعدادات لكن الجهاز مش بيدعمها دلوقتي (اتشالت)
    lock.biometricAvailable.value = false;

    lock.lockNow();
    await pumpLock(tester);

    expect(find.widgetWithText(TextButton, 'افتح بالبصمة'), findsNothing);
    for (final digit in <String>['4', '8', '2', '1']) {
      await tester.tap(find.widgetWithText(InkWell, Ar.digits(digit)).first);
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(lock.isLocked, isFalse);
  });

  testWidgets('نسيت الرقم السري: مسار الاسترجاع بكلمة سر الحساب موجود',
      (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await pumpLock(tester);

    // اللينك تحت الكيبورد في ٦٠٠px، فالدوس من غير سكرول بيقع بره الشجرة.
    await tester.ensureVisible(find.text('نسيت الرقم السري؟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نسيت الرقم السري؟'));
    await tester.pumpAndSettle();

    expect(find.text('استرجاع القفل'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'كلمة سر الحساب'), findsOneWidget);
    expect(find.text('تسجيل الخروج من الحساب'), findsOneWidget);
  });

  test('جهاز اتحط عليه حساب تاني: القفل بيتصفّر مش بيفضل على حساب مش بتاعه',
      () async {
    await lock.enableWithPin('4821');
    await lock.bindAccount('user-a');
    expect(lock.enabled.value, isTrue);

    await lock.bindAccount('user-b');

    expect(lock.enabled.value, isFalse);
    expect(lock.isLocked, isFalse);
    expect(lock.hasPin, isFalse);
  });

  test('نفس الحساب بيفضل محافظ على القفل', () async {
    await lock.enableWithPin('4821');
    await lock.bindAccount('user-a');

    await lock.bindAccount('user-a');

    expect(lock.enabled.value, isTrue);
    expect(lock.hasPin, isTrue);
  });

  test('محاولات غلط كتير بتعمل تهدئة، والعداد بيعيش بعد إعادة التشغيل',
      () async {
    await lock.enableWithPin('4821');
    for (var i = 0; i < 6; i++) {
      await lock.unlockWithPin('0000');
    }
    expect(lock.cooldownSeconds, greaterThan(0));

    // «إعادة تشغيل»: الحالة من الذاكرة بتتمسح والتخزين بيفضل
    await lock.resetForTestKeepPrefs();
    await lock.load();

    expect(lock.cooldownSeconds, greaterThan(0));
  });
}
