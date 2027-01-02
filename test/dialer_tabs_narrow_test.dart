// تاب «جهات الاتصال» كان بيتقصّر لـ«جهات ال...» على ٣٢٠ مع تكبير الخط
// ١.٣. الإصلاح: التابات بتتوزّع بالتساوي، والخط بيصغّر لحد أرضية مقروءة
// (11sp) قبل ما يقصّ. التستات هنا بتقيس بالخط الحقيقي (Cairo) — بخط
// الاختبار الافتراضي كل حرف مربّع بعرض حجم الخط، فالنص بيطلع أعرض من
// الحقيقي وكل حاجة بتتقصّر وهميًا.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/calls/call_dialer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadAppFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/cairo/Cairo-Regular.ttf',
    'assets/fonts/cairo/Cairo-Medium.ttf',
    'assets/fonts/cairo/Cairo-SemiBold.ttf',
    'assets/fonts/cairo/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(Future<ByteData>.value(
      ByteData.view(file.readAsBytesSync().buffer),
    ));
  }
  await cairo.load();

  final String? flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot == null) return;
  final File icons = File(
      '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (!icons.existsSync()) return;
  final FontLoader material = FontLoader('MaterialIcons');
  material.addFont(Future<ByteData>.value(
    ByteData.view(icons.readAsBytesSync().buffer),
  ));
  await material.load();
}

Future<void> _pump(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
    ),
    home: const CallDialerScreen(),
  ));
  await tester.pump(const Duration(milliseconds: 400));
}

const List<String> _labels = <String>['المفتاح', 'الأحدث', 'جهات الاتصال'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  testWidgets('٣٢٠ مع تكبير ١.٣: التابات التلاتة كاملين من غير قص',
      (WidgetTester tester) async {
    await _pump(tester, const Size(320, 640), textScale: 1.3);

    for (final String label in _labels) {
      final RenderParagraph paragraph =
          tester.renderObject<RenderParagraph>(find.text(label));
      expect(paragraph.didExceedMaxLines, isFalse,
          reason: 'تاب «$label» اتقصّر على ٣٢٠ مع تكبير ١.٣');
    }
  });

  testWidgets('٣٢٠ مع تكبير ١.٣: الخط صغّر بس ما نزلش تحت الأرضية المقروءة',
      (WidgetTester tester) async {
    await _pump(tester, const Size(320, 640), textScale: 1.3);

    for (final String label in _labels) {
      final Text text = tester.widget<Text>(find.text(label));
      final double? size = text.style?.fontSize;
      expect(size, isNotNull, reason: 'تاب «$label» ملوش حجم خط صريح');
      expect(size!, greaterThanOrEqualTo(11),
          reason: 'تاب «$label» نزل تحت 11sp — بقى مش مقروء');
    }
    // «جهات الاتصال» هو أطول تاب، فده اللي لازم يصغّر على ٣٢٠ مع ١.٣.
    final Text longest = tester.widget<Text>(find.text('جهات الاتصال'));
    expect(longest.style?.fontSize, lessThan(15),
        reason: 'تاب «جهات الاتصال» ما صغّرش على ٣٢٠ مع تكبير ١.٣');
  });

  testWidgets('٣٦٠ من غير تكبير: الخط فضل ١٥ — مفيش تصغير بلا داعي',
      (WidgetTester tester) async {
    await _pump(tester, const Size(360, 780));

    for (final String label in _labels) {
      final Text text = tester.widget<Text>(find.text(label));
      expect(text.style?.fontSize, 15,
          reason: 'تاب «$label» صغّر على ٣٦٠ من غير ما يكون محتاج');
    }
  });
}
