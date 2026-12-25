import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/settings/accessibility_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بند «الوصول»: شاشة كاملة ورا الصف، وكل خيار فيها بيكتب في التخزين
/// وبيرجع زي ما هو بعد إعادة الرسم.
Widget _app() => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: const AccessibilitySettingsScreen(),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppSettings.instance.load();
    await AppSettingsStore.instance.load();
  });

  testWidgets('حجم النص: أربع اختيارات، والاختيار بيتحفظ ويطبّق',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    for (final String label in <String>['صغير', 'عادي', 'كبير', 'أكبر']) {
      expect(find.text(label), findsOneWidget, reason: 'الاختيار «$label»');
    }

    await tester.tap(find.text('كبير'));
    await tester.pumpAndSettle();

    expect(AppSettings.instance.textScale.value, closeTo(1.15, 0.001),
        reason: 'القيمة اللي التطبيق بيقرا منها اتغيرت');
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getDouble('chat_text_scale_v1'), closeTo(1.15, 0.001),
        reason: 'القيمة اتكتبت في التخزين، مش في الذاكرة بس');

    // إعادة رسم الشاشة من جديد: الاختيار لازم يفضل عليه.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(AppSettings.instance.textScale.value, closeTo(1.15, 0.001));
  });

  testWidgets('تقليل الحركة: السويتش بيكتب في التخزين وبيفضل بعد الرسم',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.reduceMotion.value, isFalse,
        reason: 'الافتراضي إن الحركة شغالة');

    await tester.tap(find.text('تقليل الحركة'));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.reduceMotion.value, isTrue);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ux.reduce_motion'), isTrue,
        reason: 'المفتاح اتكتب في التخزين');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(AppSettingsStore.instance.reduceMotion.value, isTrue,
        reason: 'القيمة فضلت بعد إعادة الرسم');
  });

  testWidgets('مفيش صف «قريبًا» في الشاشة', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.textContaining('قريبًا'), findsNothing);
  });

  testWidgets('الصف في الإعدادات بيفتح الشاشة (مش صف زينة)', (tester) async {
    tester.view.physicalSize = const Size(412, 1800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const AppUser me = AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    );
    final FakeRepository repo = FakeRepository(me: me);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SettingsScreen(
        repository: repo,
        auth: AuthService(),
        me: me,
        onSignOut: () async {},
      ),
    ));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('الوصول'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('الوصول'));
    await tester.pumpAndSettle();

    expect(find.byType(AccessibilitySettingsScreen), findsOneWidget,
        reason: 'الصف بيفتح شاشة الوصول فعلًا');
    expect(find.text('حجم نص الرسايل'), findsOneWidget);
  });
}
