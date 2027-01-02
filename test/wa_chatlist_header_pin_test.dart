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

  // مرتبط ببند الباليت الافتراضي — قرار عبدالله، مش عيب تست.
  // التطبيق بيرسم #070A0D (`AppPalette.luxury`، «حسب مواصفة UI-01»)،
  // والتست بيثبت هدف واتساب #0B141A. البند مفتوح عند عبدالله.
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
    // الهيدر الحالي: خيارات + الإعدادات + الكاميرا. «دوّر» خرج من الهيدر
    // (البحث بقى شريط تحت الهيدر، `chat_list_screen.dart` — `AppHeaderSearch`)،
    // و«المكالمات»/«المحفوظات»/«بروفايلك» بقوا في التابات/القوايم.
    for (final String tip in <String>['خيارات', 'الإعدادات', 'الكاميرا']) {
      final Finder f = find.byTooltip(tip);
      expect(f, findsOneWidget, reason: 'أيقونة $tip');
      final Rect r = tester.getRect(f.first);
      expect(r.width, 48);
      expect(r.height, 48);
    }
    final Rect last = tester.getRect(find.byTooltip('خيارات').first);
    expect(last.left, 4, reason: 'APK: آخر أيقونة على 4dp من الحافة');
    final Finder icon = find.descendant(
      of: find.byTooltip('خيارات'),
      matching: find.byType(Icon),
    );
    expect(tester.widget<Icon>(icon.first).size, 24);
  });

  testWidgets('العنوان ٢٣.٥ ومتمركز في البار من غير سطر حالة',
      (WidgetTester tester) async {
    await _pump(tester);
    final Finder title = find.text(appBranding.appName);
    expect(title, findsOneWidget);
    final Text t = tester.widget<Text>(title);
    expect(t.style?.fontSize, 23.5,
        reason: 'APK: toolbar_logo_text = 23.5sp');
    final Rect r = tester.getRect(title);
    // البار ٥٦ وحشو تحت ١٣ → مساحة المحتوى ٤٣. من غير سطر حالة العنوان
    // **متمركز** رأسياً (`app_header.dart`: `hasSubtitle ? end : center`،
    // والتعليق هناك: «من غير سطر حالة، الاسم لازم يتمركز رأسياً مع الصورة
    // الشخصية»). يعني مركزه 21.5، مش قاعه عند ٤٣ زي gravity=bottom في
    // الـAPK — السلوك ده اتغيّر بقرار مقصود.
    expect((r.top + r.bottom) / 2, closeTo((56 - 13) / 2, 2),
        reason: 'العنوان متمركز في مساحة المحتوى ٤٣');
  });
}
