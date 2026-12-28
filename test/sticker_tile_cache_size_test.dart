import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/tokens.dart';

/// بلاطة الملصق بتفك الترميز بحجم البلاطة، مش بحجم الملف.
///
/// ملصق ١٠٢٤×١٠٢٤ كان بيتفك كامل (٤ ميجا في الذاكرة لصورة واحدة) عشان
/// يترسم في مربع ٦٤. `cacheWidth`/`cacheHeight` بيخلّي الفك على المقاس
/// المطلوب × كثافة الشاشة.

class _Store extends StickerStore {
  _Store(this._packs);
  final List<StickerPack> _packs;

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
}

/// PNG رمادي ١٠٢٤×١٠٢٤ مبني يدوي (مفيش مكتبة صور في التست).
Uint8List _png(int side) {
  final Uint8List raw = Uint8List((side + 1) * side);
  for (var y = 0; y < side; y++) {
    raw[y * (side + 1)] = 0; // filter: none
  }
  final List<int> idat = ZLibEncoder().convert(raw);

  List<int> chunk(String type, List<int> data) {
    final List<int> body = <int>[...type.codeUnits, ...data];
    final int crc = _crc32(body);
    return <int>[
      ..._u32(data.length),
      ...body,
      ..._u32(crc),
    ];
  }

  final List<int> ihdr = <int>[
    ..._u32(side), ..._u32(side),
    8, // bit depth
    0, // grayscale
    0, 0, 0,
  ];
  return Uint8List.fromList(<int>[
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    ...chunk('IHDR', ihdr),
    ...chunk('IDAT', idat),
    ...chunk('IEND', <int>[]),
  ]);
}

List<int> _u32(int v) => <int>[(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];

int _crc32(List<int> data) {
  var crc = 0xFFFFFFFF;
  for (final int b in data) {
    crc ^= b;
    for (var i = 0; i < 8; i++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

void main() {
  late Directory tmp;

  setUpAll(() {
    tmp = Directory.systemTemp.createTempSync('sticker_cache');
  });
  tearDownAll(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Future<void> pump(WidgetTester tester, StickerPack pack, {double dpr = 3}) async {
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: StickerPickerSheet(store: _Store(<StickerPack>[pack]))),
      ),
    ));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('كل بلاطة ملف/أصل بتتفك بحجم البلاطة × DPR مش بحجم الملف', (tester) async {
    final File file = File('${tmp.path}/big.png')..writeAsBytesSync(_png(1024));
    final StickerPack pack = StickerPack(
      id: 'pack-local',
      name: 'حزمة',
      stickers: <StickerItem>[
        StickerItem(id: 'local-0', path: file.path, localFilePath: file.path),
      ],
    );
    await pump(tester, pack);

    final int expected = ((Sizes.stickerTileMin - Space.u16) * 3).round();
    // كل `Image` جاي من ملف أو أصل (مش CachedMediaImage) لازم يكون مغلّف
    // بـ`ResizeImage` بالمقاس ده. الملف المحلي ١٠٢٤×١٠٢٤ والأصول المدمجة
    // الاتنين داخلين في الشرط.
    final Iterable<Image> images = tester.widgetList<Image>(find.byType(Image));
    var checked = 0;
    for (final Image img in images) {
      final ImageProvider provider = img.image;
      if (provider is! ResizeImage) continue;
      final ResizeImage resized = provider;
      // ignore: avoid_print
      print('STICKER ${provider.width}×${provider.height} expected=$expected');
      expect(resized.width, expected);
      expect(resized.height, expected);
      expect(resized.width, isNot(1024), reason: 'مش حجم الملف');
      checked++;
    }
    expect(checked, greaterThan(0), reason: 'مفيش ولا بلاطة اتفحصت');
    // والشكل ما اتغيّرش.
    final Image first = images.first;
    expect(first.fit, BoxFit.contain);
    expect(first.width, Sizes.stickerTileMin - Space.u16);
  });

  testWidgets('المقاس ثابت مهما كانت كثافة الشاشة النسبية', (tester) async {
    final File file = File('${tmp.path}/big2.png')..writeAsBytesSync(_png(1024));
    final StickerPack pack = StickerPack(
      id: 'pack-local2',
      name: 'حزمة',
      stickers: <StickerItem>[
        StickerItem(id: 'local-1', path: file.path, localFilePath: file.path),
      ],
    );
    await pump(tester, pack, dpr: 1);
    final Image image = tester.widget<Image>(find.byType(Image).first);
    final ResizeImage resized = image.image as ResizeImage;
    expect(resized.width, (Sizes.stickerTileMin - Space.u16).round());
    expect(image.width, Sizes.stickerTileMin - Space.u16);
  });

  testWidgets('الملصق البعيد لسه على CachedMediaImage', (tester) async {
    final StickerPack pack = StickerPack(
      id: 'pack-remote',
      name: 'حزمة',
      stickers: <StickerItem>[
        StickerItem(id: 'remote-0', path: 'https://example.invalid/a.webp'),
      ],
    );
    await pump(tester, pack);
    expect(find.byType(CachedMediaImage), findsWidgets,
        reason: 'البعيد بيمر على CachedMediaImage (اللي بيحسب cacheWidth جوّاه)');
    // التمرير لـ`cacheWidth` من هنا مش حاصل: البلاطة البعيدة بتتفك جوه
    // `CachedMediaImage` (وعلى الويب ممنوع تمريره)، فالحساب مسؤوليتها.
  });
}
