import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_lock_service.dart';
import 'package:messenger/features/lock/app_lock_gate.dart';
import 'package:messenger/features/lock/lock_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// حارس لترتيب التهيئة في `lib/main.dart`.
///
/// التهيئة غير الحرجة (Crashlytics وخدمة الإشعارات) اتأجلت لبعد أول فريم
/// عشان الإقلاع البارد. الاختبارات دي بتثبت إن اللي **مش** مسموح يتأجل
/// فضل قبله:
///  - حالة قفل التطبيق بتتقرأ قبل أول فريم، فمفيش لحظة محتوى مكشوف.
///  - Supabase (وFirebase لو متفعل) بيتعملوا قبل runApp، فلو فشلوا
///    التطبيق مش بيفتح على محتوى.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ترتيب التهيئة في main.dart', () {
    late String src;

    setUpAll(() {
      src = File('lib/main.dart').readAsStringSync();
      // نشتغل على الكود الفعلي من غير التعليقات، عشان تعليق فيه اسم
      // دالة ما يتحسبش تنفيذ.
      src = src
          .split('\n')
          .where((line) => !line.trimLeft().startsWith('//'))
          .join('\n');
    });

    test('حالة القفل بتتقرأ قبل أول فريم', () {
      final lock = src.indexOf('AppLockService.instance.load()');
      final runApp = src.indexOf('runApp(const MessengerApp())');
      expect(lock, greaterThanOrEqualTo(0), reason: 'مفيش قراءة لقفل التطبيق');
      expect(runApp, greaterThanOrEqualTo(0));
      expect(lock, lessThan(runApp),
          reason: 'قفل التطبيق لازم يتقرأ قبل runApp وإلا المحتوى بيبان لحظة');
    });

    test('Supabase بيتعمل قبل أول فريم', () {
      final supa = src.indexOf('Supabase.initialize(');
      final runApp = src.indexOf('runApp(const MessengerApp())');
      expect(supa, greaterThanOrEqualTo(0));
      expect(supa, lessThan(runApp),
          reason: 'لو Supabase اتأخر، الشاشة بتفتح قبل ما الجلسة تتقرأ');
    });

    test('Firebase بيتعمل قبل أول فريم (لو متفعل)', () {
      final fb = src.indexOf('Firebase.initializeApp(');
      final runApp = src.indexOf('runApp(const MessengerApp())');
      expect(fb, greaterThanOrEqualTo(0));
      expect(fb, lessThan(runApp));
    });

    test('التقاط الأخطاء وخدمة الإشعارات بعد أول فريم', () {
      final runApp = src.indexOf('runApp(const MessengerApp())');
      final crash = src.indexOf('CrashReporting.init()');
      final notif = src.indexOf('NotificationService.instance.init()');
      expect(crash, greaterThan(runApp),
          reason: 'Crashlytics لازم يفضل بعد runApp (تأجيل مقصود)');
      expect(notif, greaterThan(runApp),
          reason: 'خدمة الإشعارات لازم تفضل بعد runApp (تأجيل مقصود)');
    });
  });

  group('بوابة القفل بتغطي المحتوى', () {
    final AppLockService lock = AppLockService.instance;

    setUp(() async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await lock.resetForTest();
      await lock.load();
    });

    testWidgets('محتوى مقفول: شاشة القفل فوقه والسيمانتكس مقفولة', (tester) async {
      await lock.enableWithPin('4821');
      lock.lockNow();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const AppLockGate(
          child: Scaffold(body: Center(child: Text('محتوى المحادثات'))),
        ),
      ));
      await tester.pumpAndSettle();

      expect(find.byType(AppLockScreen), findsOneWidget);
      // المحتوى في الشجرة (حالته محفوظة) بس مش مقروء ولا بيتحرك.
      final semantics = tester.widgetList<ExcludeSemantics>(
        find.byType(ExcludeSemantics),
      );
      expect(semantics.any((w) => w.excluding), isTrue,
          reason: 'المحتوى لازم يتقفل على قارئ الشاشة');
      final tickers = tester.widgetList<TickerMode>(find.byType(TickerMode));
      expect(tickers.any((w) => !w.enabled), isTrue,
          reason: 'أنيميشن المحتوى لازم يقف والقفل ظاهر');
    });

    testWidgets('بعد الفتح: المحتوى بيبان وشاشة القفل بتختفي', (tester) async {
      await lock.enableWithPin('4821');
      lock.lockNow();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.dark(),
        home: const AppLockGate(
          child: Scaffold(body: Center(child: Text('محتوى المحادثات'))),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.byType(AppLockScreen), findsOneWidget);

      lock.locked.value = false;
      await tester.pumpAndSettle();
      expect(find.byType(AppLockScreen), findsNothing);
      expect(find.text('محتوى المحادثات'), findsOneWidget);
    });
  });
}
