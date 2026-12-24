import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_settings.dart';
import 'package:messenger/data/theme_mode_service.dart';
import 'package:messenger/features/settings/appearance_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// الوضع الفاتح: ظاهر في «المظهر» بس مقفول ومكتوب تحته «سيتوفر قريبًا»،
/// والضغط عليه مبيغيّرش الوضع.
Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
      File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final iconFile = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFile.existsSync()) {
    final iconLoader = FontLoader('MaterialIcons');
    iconLoader.addFont(Future<ByteData>.value(
      ByteData.view(iconFile.readAsBytesSync().buffer),
    ));
    await iconLoader.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    AppSettings.instance.textScale.value = 1.0;
    ThemeModeService.instance.mode.value = ThemeMode.dark;
  });

  testWidgets('الوضع الفاتح ظاهر ومقفول ومكتوب تحته «سيتوفر قريبًا»',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, widget) => Directionality(
        textDirection: TextDirection.rtl,
        child: widget ?? const SizedBox.shrink(),
      ),
      home: const AppearanceScreen(),
    ));
    await tester.pumpAndSettle();

    // الصف ظاهر بنفس شكل باقي الصفوف.
    expect(find.text('فاتح'), findsOneWidget);
    expect(find.text('سيتوفر قريبًا'), findsOneWidget);

    // الضغط عليه مبيغيّرش الوضع.
    await tester.tap(find.text('فاتح'));
    await tester.pumpAndSettle();
    expect(ThemeModeService.instance.mode.value, ThemeMode.dark,
        reason: 'الوضع الفاتح مش جاهز — الضغط عليه مبيعملش حاجة');

    // باقي الخيارات شغالة زي ما هي.
    await tester.tap(find.text('حسب النظام'));
    await tester.pumpAndSettle();
    expect(ThemeModeService.instance.mode.value, ThemeMode.system);
  });
}
