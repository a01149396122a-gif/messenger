// صف «إرسال إشعار تجريبي» في صفحة الإشعارات: الدوسة على «إرسال» بتوصل
// لمسار المعاينة الحقيقي مرة واحدة، والزر بيتقفل وهو شغّال، ولو المعاينة
// ماظهرتش المستخدم بيعرف ليه.
//
// flutter test test/audit/notifications_test_button_test.dart
import 'dart:async';

// ignore_for_file: deprecated_member_use
// نفس التنبيه اللي في كل ملفات التستات التانية اللي بتستورد material.dart
// (الريبو كله بيستوردها كده)، ومش من شغلي أغيّر نمط الاستيراد في الريبو.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/settings/notifications_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
  await tester.pump(const Duration(seconds: 1));
  tester.takeException();
}

Widget _app(Widget home) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: home,
  );
}


/// مقاس الشاشة في الاختبار أطول من الافتراضي (800×600) عشان الصفحة كلها
/// تتبني — صف الإشعار التجريبي في آخرها والـListView بيبني الظاهر بس.
Future<void> _pumpScreen(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(412, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(screen));
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('الصف موجود وبضغطة واحدة بيبعت معاينة واحدة', (tester) async {
    var sent = 0;
    await _pumpScreen(tester, NotificationsSettingsScreen(
      sendTestNotification: () async {
        sent++;
        return true;
      },
    ));

    expect(find.text('إرسال إشعار تجريبي'), findsOneWidget);

    await tester.tap(find.text('إرسال'));
    await _settle(tester);

    expect(sent, 1);
  });

  testWidgets('الزر بيتقفل وهو بيبعت فمفيش إشعارين من دوسة مكررة',
      (tester) async {
    var sent = 0;
    final Completer<bool> pending = Completer<bool>();
    await _pumpScreen(tester, NotificationsSettingsScreen(
      sendTestNotification: () {
        sent++;
        return pending.future;
      },
    ));

    await tester.tap(find.text('إرسال'));
    await tester.pump();
    // دوسة تانية والمسار لسه شغّال: ماتوصلش.
    await tester.tap(find.text('إرسال'), warnIfMissed: false);
    await tester.pump();
    expect(sent, 1);

    pending.complete(true);
    await _settle(tester);
    // خلص: الزر رجع شغّال.
    await tester.tap(find.text('إرسال'));
    await _settle(tester);
    expect(sent, 2);
  });

  testWidgets('لو المعاينة ماظهرتش بيقول للمستخدم السبب', (tester) async {
    await _pumpScreen(tester, NotificationsSettingsScreen(
      sendTestNotification: () async => false,
    ));

    await tester.tap(find.text('إرسال'));
    await _settle(tester);

    expect(
        find.text(
            'الإشعار التجريبي ماظهرش — اتأكد من إذن الإشعارات، أو إن قناة «الرسايل» مش مكتومة، أو إن نوع الرسايل مش مقفول.'),
        findsOneWidget);
  });

  testWidgets('ولو ظهرت مفيش تنبيه زيادة', (tester) async {
    await _pumpScreen(tester, NotificationsSettingsScreen(
      sendTestNotification: () async => true,
    ));

    await tester.tap(find.text('إرسال'));
    await _settle(tester);

    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('لو المسار رمى استثناء الزر مابيتعلّقش', (tester) async {
    var sent = 0;
    await _pumpScreen(tester, NotificationsSettingsScreen(
      sendTestNotification: () async {
        sent++;
        if (sent == 1) throw StateError('boom');
        return true;
      },
    ));

    await tester.tap(find.text('إرسال'));
    await _settle(tester);
    expect(find.byType(SnackBar), findsOneWidget);

    await tester.tap(find.text('إرسال'));
    await _settle(tester);
    expect(sent, 2);
  });
}
