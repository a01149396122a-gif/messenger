// شاشة الإعدادات بتتمرّر: الأقسام اللي تحت (زي «الإشعارات») لازم توصل
// بالسحب. الفحص ده اتولد من فشل `settings_shots_test.dart:259` —
// `scrollUntilVisible` رمى «Bad state: No element»، وكان لازم نتأكد إن
// السبب في التست مش في الشاشة (شاشة مابيتوصلش لتحت = عيب مستخدم حقيقي).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('السحب لتحت بيوصل لقسم «الإشعارات»',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ThemeModeService.instance.mode.value = ThemeMode.dark;
    AppSettings.instance.textScale.value = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final FakeRepository repo = FakeRepository();
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: SettingsScreen(repository: repo, auth: AuthService(), me: repo.me),
    ));
    await tester.pumpAndSettle();

    // القايمة موجودة وبتتمرّر — ده اللي الفحص بيتأكد منه مش بس وجود النص.
    final Finder list = find.byType(Scrollable).first;
    expect(list, findsOneWidget, reason: 'شاشة الإعدادات مالهاش قايمة تتمرّر');

    final Finder target = find.text('الإشعارات');
    expect(target, findsWidgets, reason: 'قسم «الإشعارات» مش في الشجرة أصلًا');

    final double before = tester.getRect(target.first).top;
    // سحب لفوق = المحتوى يطلع = الأقسام اللي تحت تبان.
    await tester.drag(list, const Offset(0, -600));
    await tester.pumpAndSettle();
    final double after = tester.getRect(target.first).top;

    expect(after, lessThan(before),
        reason: 'السحب مابيحرّكش المحتوى — الشاشة مش بتتمرّر');
    expect(tester.getRect(target.first).top, lessThan(844),
        reason: 'قسم «الإشعارات» لسه تحت الشاشة بعد السحب');
  });
}
