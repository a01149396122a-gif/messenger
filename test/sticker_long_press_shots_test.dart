@Tags(['golden'])
library;

// ignore_for_file: deprecated_member_use

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// لقطات شيت الضغط المطوّل على ملصق، 412 داكن.
/// SHOT_TAG=before|after flutter test test/sticker_long_press_shots_test.dart --update-goldens

class _Store extends StickerStore {
  _Store(this._packs);
  final List<StickerPack> _packs;
  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>['pack-b-1'];
  @override
  Future<bool> toggleFavorite(String stickerId, {required bool isFavorite}) async =>
      !isFavorite;
  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {}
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

bool get _fontsReady =>
    File('$_sdkFonts/Roboto-Regular.ttf').existsSync() &&
    File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf')
        .existsSync();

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
  final arabic =
      File('assets/fonts/noto_sans_arabic/NotoSansArabic-Regular.ttf');
  if (arabic.existsSync()) {
    final noto = FontLoader('Noto Sans Arabic');
    noto.addFont(
      Future<ByteData>.value(ByteData.view(arabic.readAsBytesSync().buffer)),
    );
    await noto.load();
  }
}

StickerPack _pack(String id, String name, int count) => StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[
        for (var i = 0; i < count; i++)
          StickerItem(id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadAppFonts);

  final tag = Platform.environment['SHOT_TAG'] ?? 'after';

  testWidgets('شيت الضغط المطوّل — 412', skip: !_fontsReady, (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final base = AppTheme.dark();
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ', 2),
      _pack('pack-b', 'حزمة الملصقات الجديدة', 3),
    ]);
    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: base.copyWith(
        textTheme: base.textTheme.apply(fontFamily: 'Noto Sans Arabic'),
      ),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: StickerPickerSheet(store: store)),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-b')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final tile = find.byKey(const ValueKey<String>('sticker_tile_pack-b-0'));
    if (tile.evaluate().isNotEmpty) {
      await tester.longPress(tile);
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('shots/qa/sticker_long_press_${tag}_412.png'),
    );
  });
}
