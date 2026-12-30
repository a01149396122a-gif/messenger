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

/// لقطة شاشة «استيراد ملصقات» بعرض ٣٦٠dp — نفس مقاس موبايل عبدالله.
///
/// بيتشغل بـ:
///   flutter test test/sticker_folder_import_shots_test.dart --update-goldens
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

  // الخط الافتراضي للاختبار: من غيره أي نص من غير عائلة صريحة بيطلع
  // مربعات، واللقطة تبان مكسورة وهي مش مكسورة.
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

SafStickerFile _file(
  String name, {
  bool animated = false,
  String? packId,
  String? packName,
  String? hash,
}) =>
    SafStickerFile(
      uri: 'content://test/$name',
      displayName: name,
      sizeBytes: 2048,
      width: 512,
      height: 512,
      animated: animated,
      contentHash: hash ?? 'h-$name',
      packId: packId,
      packName: packName,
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

  testWidgets('استيراد ملصقات من مجلد واتساب ٣٦٠', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.runAsync(_loadFonts);

    final listing = SafFolderListing(
      treeUri: 'content://com.android.externalstorage.documents/tree/primary%3AAndroid',
      folderName: 'WhatsApp Stickers',
      files: <SafStickerFile>[
        _file('STK-1.webp', packId: 'p1', packName: 'قطط وكلاب'),
        _file('STK-2.webp', packId: 'p1', packName: 'قطط وكلاب'),
      ],
    );
    final groups = groupSafFiles(
      <SafStickerFile>[
        for (var i = 0; i < 24; i++)
          _file('cats-$i.webp', packId: 'p1', packName: 'قطط وكلاب'),
        for (var i = 0; i < 8; i++)
          _file('meme-$i.webp', animated: true, packId: 'p2', packName: 'ميمز متحركة'),
        _file('meme-extra.webp', packId: 'p2', packName: 'ميمز متحركة'),
        for (var i = 0; i < 5; i++) _file('loose-$i.webp'),
        _file('loose-5.webp', hash: 'h-loose-0'),
      ],
      folderName: 'WhatsApp Stickers',
    );

    await tester.pumpWidget(
      _app(
        home: StickerFolderImportScreen(
          service: _FakeService(listing, groups),
          uid: 'u1',
          initialListing: listing,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/sticker_folder_import_360.png'),
    );
  });
}
