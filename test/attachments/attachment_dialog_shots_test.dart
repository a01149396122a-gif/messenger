import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/attachments/attachment_size_formatter.dart';
import 'package:messenger/core/theme/attachment_colors.dart';
import 'package:messenger/features/chat/attachments/widgets/attachment_error_dialog.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات ديالوج «الملف كبير» — نهاري وليلي.
/// flutter test test/attachments/attachment_dialog_shots_test.dart --update-goldens

String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('/tmp/fonts/NotoSansArabic.ttf').existsSync();

Future<void> _loadAppFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }
  final roboto = FontLoader('Roboto');
  for (final name in <String>['Regular', 'Medium', 'Bold']) {
    final file = File('$_sdkFonts/Roboto-$name.ttf');
    if (!file.existsSync()) continue;
    roboto.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  await roboto.load();
  final notoFile = File('/tmp/fonts/NotoSansArabic.ttf');
  if (notoFile.existsSync()) {
    final noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(notoFile.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  Future<void> shoot(WidgetTester tester, String name, {required bool dark}) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final base = dark ? AppTheme.dark() : AppTheme.light();
    final theme = base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
    );
    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              backgroundColor: AttachmentColors.of(context).surfaceDialog,
              body: Center(
                child: AttachmentErrorDialog(
                  kind: AttachmentErrorKind.oversize,
                  fileName: 'مقابلة-الشغل.mp4',
                  fileSize: AttachmentSizeFormatter.format(68 * 1048576),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/oversize_$name.png'),
    );
  }

  testWidgets('فوق الحد — نهاري', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'light', dark: false);
  });

  testWidgets('فوق الحد — ليلي', skip: !_fontsReady, (tester) async {
    await shoot(tester, 'dark', dark: true);
  });
}
