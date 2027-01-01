import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/numerals.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/features/lock/app_lock_gate.dart';
import 'package:messenger/features/lock/lock_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final AppLockService lock = AppLockService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await lock.resetForTest();
    // الحساب الحقيقي (PBKDF2 في isolate) مش بيخلص جوه zone التست، فبنحقن
    // حساب رخيص وحتمي — منطق القفل نفسه هو اللي بيتقاس.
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

  testWidgets('شاشة القفل بتظهر لوحدها من غير أي محتوى', (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await pumpLock(tester);

    expect(find.text('رسايل مقفول'), findsOneWidget);
    expect(find.text('نسيت الرقم السري؟'), findsOneWidget);
    // مفيش حقل نص مكشوف للرقم السري: الأرقام بتتلمس من اللوحة.
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('كتابة الرقم الصح بتفتح القفل', (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await pumpLock(tester);

    for (final digit in <String>['4', '8', '2', '1']) {
      await tester.tap(find.widgetWithText(InkWell, Ar.digits(digit)).first);
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(lock.isLocked, isFalse);
  });

  testWidgets('الرقم الغلط بيعرض رسالة ويسيب القفل مقفول', (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await pumpLock(tester);

    for (final digit in <String>['1', '1', '1', '1']) {
      await tester.tap(find.widgetWithText(InkWell, Ar.digits(digit)).first);
      await tester.pump();
    }
    await tester.tap(find.byIcon(Icons.check));
    await tester.pumpAndSettle();

    expect(lock.isLocked, isTrue);
    expect(find.textContaining('الرقم غلط'), findsOneWidget);
  });

  testWidgets('نسيت الرقم السري بيفتح مسار الاسترجاع بكلمة سر الحساب',
      (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();
    await pumpLock(tester);

    await tester.ensureVisible(find.text('نسيت الرقم السري؟'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نسيت الرقم السري؟'));
    await tester.pumpAndSettle();

    expect(find.text('استرجاع القفل'), findsOneWidget);
    expect(find.text('كلمة سر الحساب'), findsOneWidget);
    expect(find.text('تسجيل الخروج من الحساب'), findsOneWidget);
    expect(find.text('افتح التطبيق'), findsOneWidget);
  });

  testWidgets('البوابة بتغطي المحتوى والتطبيق مقفول وبتشيله لما يفتح',
      (tester) async {
    await lock.enableWithPin('4821');
    lock.lockNow();

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: AppLockGate(
        child: const Scaffold(body: Center(child: Text('محتوى المحادثات'))),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('رسايل مقفول'), findsOneWidget);
    expect(find.text('محتوى المحادثات'), findsOneWidget,
        reason: 'المحتوى بيفضل في الشجرة (حالته محفوظة) بس متغطي');

    await lock.unlockWithPin('4821');
    await tester.pumpAndSettle();
    expect(find.text('رسايل مقفول'), findsNothing);
    expect(find.text('محتوى المحادثات'), findsOneWidget);
  });
}
