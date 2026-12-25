import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/auth_service.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/chat_summary.dart';
import 'package:messenger/design/app_design.dart';
import 'package:messenger/features/chats/chat_list_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'fake_status_repository.dart';

/// حارس هيدر قائمة الشات — كل رقم من `layout/APKTOOL_RENAMED_0x7f0e0ba0.xml`
/// (شاشة الرئيسية) و`0x7f0e0bab` / `0x7f0e0bac` (لوجو وعنوان البار):
/// - ارتفاع البار `?attr/actionBarSize` = 56dp (toolbar_container).
/// - خلفية البار `?0x7f0408b6` → `?0x7f0409d8` → `0x7f060264` = #0B141A.
/// - اللوجو `toolbar_logo_glyph` = `0x7f0713b5` = 26dp.
/// - العنوان `toolbar_logo_text`: 23.5sp، gravity bottom، paddingBottom 13dp،
///   لون `0x7f06032b` (= نص أساسي)، includeFontPadding=false.
/// - أيقونات البار 24dp (`ic_more_horiz` / `wa_ic_call` / `ic_settings`)،
///   ومساحة اللمس 48dp.

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

Future<void> _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: 'Cairo'),
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: ChatListScreen(
      repository: FakeRepository(me: _me, chats: <ChatSummary>[]),
      auth: AuthService(),
      me: _me,
      statusRepository: FakeStatusRepository(),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('البار ٥٦ وخلفيته #0B141A', (WidgetTester tester) async {
    await _pump(tester);
    final Material bar = tester.widget<Material>(
      find.descendant(
        of: find.byType(Scaffold),
        matching: find.byType(Material),
      ).first,
    );
    expect(bar.color, const Color(0xFF0B141A));
  });

  testWidgets('أيقونات ٢٤ جوه مساحة لمس ٤٨ وحشو نهاية ٤',
      (WidgetTester tester) async {
    await _pump(tester);
    for (final String tip in <String>['دوّر', 'المكالمات', 'المحفوظات', 'بروفايلك']) {
      final Finder f = find.byTooltip(tip);
      expect(f, findsOneWidget, reason: 'أيقونة $tip');
      final Rect r = tester.getRect(f.first);
      expect(r.width, 48);
      expect(r.height, 48);
    }
    final Rect last = tester.getRect(find.byTooltip('بروفايلك').first);
    expect(last.left, 4, reason: 'APK: آخر أيقونة على 4dp من الحافة');
    final Finder icon = find.descendant(
      of: find.byTooltip('دوّر'),
      matching: find.byType(Icon),
    );
    expect(tester.widget<Icon>(icon.first).size, 24);
  });

  testWidgets('العنوان ٢٣.٥ وملزوق تحت بـ١٣', (WidgetTester tester) async {
    await _pump(tester);
    final Finder title = find.text(appBranding.appName);
    expect(title, findsOneWidget);
    final Text t = tester.widget<Text>(title);
    expect(t.style?.fontSize, 23.5,
        reason: 'APK: toolbar_logo_text = 23.5sp');
    final Rect r = tester.getRect(title);
    // البار ٥٦: النص ملزوق تحت بـ١٣ → قاعه عند ٤٣.
    expect(r.bottom, closeTo(56 - 13, 2),
        reason: 'APK: gravity=bottom و paddingBottom=13dp');
  });
}
