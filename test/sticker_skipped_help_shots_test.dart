@Tags(<String>['golden'])
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/stickers/saf_import.dart';
import 'package:messenger/data/stickers/saf_import_channel.dart';
import 'package:messenger/data/stickers/saf_import_service.dart';
import 'package:messenger/features/chat/sticker_folder_import_screen.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطة «الملف مش مقروء» — السطر والحلول — بعرض ٣٦٠dp.
///
/// بيتشغل بـ:
///   flutter test test/sticker_skipped_help_shots_test.dart --update-goldens
String get _sdkFonts {
  final fromEnv = Platform.environment['FLUTTER_ROOT'];
  final root = fromEnv != null && fromEnv.isNotEmpty
      ? fromEnv
      : File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts';
}

Future<void> _loadFonts() async {
  final iconFile = File('$_sdkFonts/MaterialIcons-Regular.otf');
  if (iconFile.existsSync()) {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(
      Future<ByteData>.value(ByteData.view(iconFile.readAsBytesSync().buffer)),
    );
    await icons.load();
  }

  final cairo = FontLoader('Cairo');
  var hasCairo = false;
  for (final weight in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/cairo/Cairo-$weight.ttf');
    if (!file.existsSync()) continue;
    hasCairo = true;
    cairo.addFont(
      Future<ByteData>.value(ByteData.view(file.readAsBytesSync().buffer)),
    );
  }
  if (hasCairo) await cairo.load();

  // من غيره أي نص من غير عائلة صريحة بيطلع مربعات، واللقطة تبان مكسورة
  // وهي مش مكسورة.
  final notoFile = File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (notoFile.existsSync()) {
    for (final family in <String>['FlutterTest', 'Roboto', 'Noto Sans Arabic']) {
      final loader = FontLoader(family);
      loader.addFont(
        Future<ByteData>.value(
          ByteData.view(notoFile.readAsBytesSync().buffer),
        ),
      );
      await loader.load();
    }
  }
}

SafStickerFile _file(String name, {String? skipReason}) => SafStickerFile(
      uri: 'content://test/$name',
      displayName: name,
      sizeBytes: 2048,
      width: 512,
      height: 512,
      contentHash: 'h-$name',
      packId: 'p1',
      packName: 'قطط وكلاب',
      skipReason: skipReason,
    );

class _FakeService extends StickerSafImportService {
  _FakeService(this.listing, this.packGroups);

  final SafFolderListing listing;
  final List<SafPackGroup> packGroups;

  @override
  Future<SafFolderListing?> pickFolder() async => listing;

  @override
  Future<List<SafPackGroup>> groups(SafFolderListing listing) async => packGroups;
}

Widget _app({required Widget home}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Cairo'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الملف مش مقروء: السطر والحلول ٣٦٠', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(_loadFonts);

    final listing = SafFolderListing(
      treeUri: 'content://test/tree',
      folderName: 'WhatsApp Stickers',
      files: <SafStickerFile>[
        for (var i = 0; i < 6; i++) _file('cats-$i.webp'),
        _file('big.webp', skipReason: 'الملف مش مقروء'),
        _file('huge.webp', skipReason: 'الملف مش مقروء'),
        _file('not-image.webp', skipReason: 'الملف مش مقروء'),
      ],
    );

    await tester.pumpWidget(
      _app(
        home: StickerFolderImportScreen(
          service: _FakeService(
            listing,
            groupSafFiles(listing.files, folderName: 'WhatsApp Stickers'),
          ),
          uid: 'u1',
          initialListing: listing,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/sticker_skipped_line_360.png'),
    );

    // وبعد الدوس: الشيت بالحلول.
    await tester.tap(find.text('إيه أعمل؟'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/sticker_skipped_help_360.png'),
    );
  });
}
