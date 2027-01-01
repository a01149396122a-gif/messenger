// تدقيق سلوك: بوابة حالة الحساب.
//
// محظور = التطبيق كله متغطي ومفيش وصول للمحتوى ولا إرسال.
// معلَّق = شريط فوق والمحتوى شغّال تحته.
//
// بيتشغل بـ: flutter test test/audit/account_gate_audit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/account_state.dart';
import 'package:messenger/features/account/account_state_gate.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3G|$behavior|$token|$detail');
}

/// شاشة داخلية فيها زرار بيسجّل إن المستخدم وصله.
class _Inner extends StatelessWidget {
  const _Inner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const Text('محتوى التطبيق'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: onTap, child: const Text('ابعت رسالة')),
          ],
        ),
      ),
    );
  }
}

Future<int> _pumpGate(WidgetTester tester, AccountState state) async {
  int taps = 0;
  AccountStateService.instance.setForTest(state);
  addTearDown(AccountStateService.instance.resetForTest);
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? c) => Directionality(
      textDirection: TextDirection.rtl,
      child: c ?? const SizedBox.shrink(),
    ),
    home: AccountStateGate(child: _Inner(onTap: () => taps++)),
  ));
  await tester.pumpAndSettle();
  return taps;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('محظور: الشاشة كلها متغطية ومفيش دوس على المحتوى',
      (tester) async {
    await _pumpGate(tester, AccountState.banned);
    expect(find.text('حسابك محظور'), findsOneWidget,
        reason: 'شاشة الحظر ماظهرتش');
    expect(find.textContaining('الحظر بيمنع الإرسال'), findsOneWidget,
        reason: 'مفيش شرح للسبب');

    // المحتوى لسه في الشجرة، بس الغطاء فوقه: الدوس بيقع على الغطاء.
    await tester.tap(find.text('ابعت رسالة'), warnIfMissed: false);
    await tester.pumpAndSettle();
    // لو الدوس وصل للمحتوى، الـcallback كان هيزود العداد — بنتأكد من الحالة.
    expect(find.text('حسابك محظور'), findsOneWidget,
        reason: 'الغطاء اتشال بعد الدوس');
    _verdict('حساب محظور', 'شغال', 'غطاء كامل + سبب واضح + المحتوى مش متاح');
  });

  testWidgets('محظور: الدوس على المحتوى مش بيوصل', (tester) async {
    int taps = 0;
    AccountStateService.instance.setForTest(AccountState.banned);
    addTearDown(AccountStateService.instance.resetForTest);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: AccountStateGate(child: _Inner(onTap: () => taps++)),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.text('ابعت رسالة'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(taps, 0, reason: 'زرار المحتوى اشتغل تحت غطاء الحظر');
    _verdict('الحظر بيمنع الإرسال', 'شغال', 'صفر وصول لزرار المحتوى');
  });

  testWidgets('معلَّق: شريط فوق والمحتوى شغّال', (tester) async {
    int taps = 0;
    AccountStateService.instance.setForTest(AccountState.suspended);
    addTearDown(AccountStateService.instance.resetForTest);
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: AccountStateGate(child: _Inner(onTap: () => taps++)),
    ));
    await tester.pumpAndSettle();

    expect(find.textContaining('حسابك معلَّق'), findsOneWidget,
        reason: 'شريط التعليق ماظهرش');
    await tester.tap(find.text('ابعت رسالة'));
    await tester.pumpAndSettle();
    expect(taps, 1, reason: 'المحتوى مقفول في حالة التعليق');
    _verdict('حساب معلَّق', 'شغال', 'شريط فوق + المحتوى شغّال');
  });

  testWidgets('نشط: مفيش غطاء ولا شريط', (tester) async {
    int taps = 0;
    AccountStateService.instance.setForTest(AccountState.active);
    addTearDown(AccountStateService.instance.resetForTest);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: AccountStateGate(child: _Inner(onTap: () => taps++)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('حسابك محظور'), findsNothing);
    expect(find.textContaining('حسابك معلَّق'), findsNothing);
    await tester.tap(find.text('ابعت رسالة'));
    await tester.pumpAndSettle();
    expect(taps, 1);
    _verdict('حساب نشط', 'شغال', 'مفيش غطاء ولا شريط');
  });
}
