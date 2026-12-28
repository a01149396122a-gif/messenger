import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/settings/app_settings_store.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/settings/chats_settings_screen.dart';
import 'package:messenger/features/settings/controls_settings_screen.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// بند «عناصر تحكم»: كل بند بيغيّر سلوك حقيقي وبيكتب في التخزين.
Widget _app(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? inner) => Directionality(
        textDirection: TextDirection.rtl,
        child: inner ?? const SizedBox.shrink(),
      ),
      home: child,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await AppSettingsStore.instance.load();
  });

  testWidgets('إرسال بـEnter: السويتش بيكتب في التخزين وبيفضل بعد الرسم',
      (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    // المفتاح انتقل لصفحة «المحادثات» (زي واتساب)، فبنفتحها هي.
    await tester.pumpWidget(_app(ChatsSettingsScreen(repository: FakeRepository())));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.enterSends.value, isFalse,
        reason: 'الافتراضي: Enter بيعمل سطر جديد');

    await tester.ensureVisible(find.text('مفتاح "الإدخال" للإرسال'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مفتاح "الإدخال" للإرسال'));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.enterSends.value, isTrue);
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('chat.enter_sends'), isTrue,
        reason: 'المفتاح اللي الشات بيقرا منه اتكتب فعلًا');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(ChatsSettingsScreen(repository: FakeRepository())));
    await tester.pumpAndSettle();
    expect(AppSettingsStore.instance.enterSends.value, isTrue);
  });

  testWidgets('اهتزاز اللمس: بيطفي الاهتزاز الحقيقي وبيفضل بعد الرسم',
      (tester) async {
    await tester.pumpWidget(_app(const ControlsSettingsScreen()));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.hapticsEnabled.value, isTrue);

    await tester.tap(find.text('اهتزاز اللمس'));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.hapticsEnabled.value, isFalse,
        reason: 'AppHaptics.trigger بيرجع بدري لما المفتاح مقفول');
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('ux.haptics_enabled'), isFalse);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(const ControlsSettingsScreen()));
    await tester.pumpAndSettle();
    expect(AppSettingsStore.instance.hapticsEnabled.value, isFalse);
  });

  testWidgets('جودة الصوت: الاختيار بيوصل للستور وبيفضل بعد الرسم',
      (tester) async {
    await tester.pumpWidget(_app(const ControlsSettingsScreen()));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.bitrateMode.value, VoiceBitrateMode.economy);

    await tester.tap(find.text('جودة عالية'));
    await tester.pumpAndSettle();

    expect(AppSettingsStore.instance.bitrateMode.value, VoiceBitrateMode.high,
        reason: 'الشات بيقرا منها وقت تسجيل الرسالة الصوتية');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(_app(const ControlsSettingsScreen()));
    await tester.pumpAndSettle();
    expect(AppSettingsStore.instance.bitrateMode.value, VoiceBitrateMode.high);
  });

  testWidgets('مفيش بند من غير مستهلك ومفيش «قريبًا»', (tester) async {
    await tester.pumpWidget(_app(const ControlsSettingsScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('قريبًا'), findsNothing);
    // المفتاحين اللي لسه من غير مستهلك في الكود مش ظاهرين.
    expect(find.text('تشغيل الرسالة الصوتية التالية تلقائيًا'), findsNothing);
    expect(find.textContaining('تقريب الهاتف'), findsNothing);
  });

  testWidgets('الصف في الإعدادات بيفتح الشاشة', (tester) async {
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
    await tester.pumpWidget(_app(SettingsScreen(
      repository: repo,
      auth: AuthService(),
      me: me,
      onSignOut: () async {},
    )));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(find.text('عناصر تحكم'), 200,
        scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('عناصر تحكم'));
    await tester.pumpAndSettle();

    expect(find.byType(ControlsSettingsScreen), findsOneWidget);
    // «إرسال بـEnter» بقى في «المحادثات»، وشاشة عناصر التحكم فيها الاهتزاز
    // وجودة الصوت.
    expect(find.text('اهتزاز اللمس'), findsOneWidget);
    expect(find.text('إرسال بـEnter'), findsNothing);
  });
}
