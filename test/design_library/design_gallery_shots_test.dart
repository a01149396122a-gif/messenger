import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/widgets/design/gallery/design_gallery_page.dart';

/// لقطة واحدة للمعرض كله: عمود فاتح وعمود غامق جانب بعض، RTL، بخط التطبيق
/// المشحون (Cairo) وخط المحادثة (Noto Naskh Arabic).
///
/// بتتشغل بـ: flutter test test/design_library/design_gallery_shots_test.dart
/// الصورة بتتحفظ في test/shots/design_gallery.png

const Key _lightBody = Key('gallery-light');
const Key _darkBody = Key('gallery-dark');
final GlobalKey _shot = GlobalKey();

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  var any = false;
  for (final path in paths) {
    final file = File(path);
    if (!file.existsSync()) continue;
    loader.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
    any = true;
  }
  if (any) await loader.load();
}

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable)
          .parent
          .parent
          .parent
          .parent
          .parent
          .path;
  return '$root/bin/cache/artifacts/material_fonts';
}

Widget _panel({required bool dark, required Key bodyKey, double? height}) {
  final theme = dark ? AppTheme.dark() : AppTheme.light();
  final content = Theme(
    data: theme,
    child: Material(
      color: theme.colorScheme.surface,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: KeyedSubtree(
          key: bodyKey,
          child: const DesignGalleryBody(scrollable: false),
        ),
      ),
    ),
  );

  return SizedBox(
    width: 390,
    height: height,
    child: content,
  );
}

void main() {
  testWidgets('لقطة معرض المكوّنات: فاتح وغامق', (tester) async {
    await _loadFont('Cairo', <String>[
      'assets/fonts/cairo/Cairo-Regular.ttf',
      'assets/fonts/cairo/Cairo-Medium.ttf',
      'assets/fonts/cairo/Cairo-SemiBold.ttf',
      'assets/fonts/cairo/Cairo-Bold.ttf',
    ]);
    await _loadFont('NotoNaskhArabic', <String>[
      'assets/fonts/noto_naskh/NotoNaskhArabic-Regular.ttf',
    ]);
    await _loadFont('MaterialIcons', <String>[
      '$_sdkFonts/MaterialIcons-Regular.otf',
    ]);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.reset);

    // مرة أولى: نقيس ارتفاع المحتوى الحقيقي لكل عمود.
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: SingleChildScrollView(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _panel(dark: false, bodyKey: _lightBody),
              _panel(dark: true, bodyKey: _darkBody),
            ],
          ),
        ),
      ),
    );
    // المؤشر والسبينر بيحرّكوا على طول، فمفيش pumpAndSettle هنا.
    await tester.pump(const Duration(milliseconds: 300));

    final lightHeight = tester.getSize(find.byKey(_lightBody)).height;
    final darkHeight = tester.getSize(find.byKey(_darkBody)).height;
    final height = lightHeight > darkHeight ? lightHeight : darkHeight;

    tester.view.physicalSize = Size(780, height);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: RepaintBoundary(
          key: _shot,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _panel(dark: false, bodyKey: _lightBody, height: height),
              _panel(dark: true, bodyKey: _darkBody, height: height),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final boundary = _shot.currentContext!.findRenderObject()!
        as RenderRepaintBoundary;

    ByteData? data;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
    });
    expect(data, isNotNull);

    final dir = Directory('test/shots');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    File('${dir.path}/design_gallery.png')
        .writeAsBytesSync(data!.buffer.asUint8List());
  });
}
