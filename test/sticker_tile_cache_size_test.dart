import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/features/chat/sticker_pack_preview_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/design_tokens.dart';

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

/// PNG رمادي مبني يدوي (مفيش مكتبة صور في التست). `width`×`height` بأي نسبة.
Uint8List _png(int width, int height) {
  final Uint8List raw = Uint8List((width + 1) * height);
  for (var y = 0; y < height; y++) {
    raw[y * (width + 1)] = 0; // filter: none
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
    ..._u32(width), ..._u32(height),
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



/// مقاس بلاطة الملصق اللي الإنتاج بيرسمه فعلًا: نفس `gridCellSide` بنفس
/// المدخل (عرض الشيت محدود بـ`Layout.maxWidthSheet`).
double tileSide(WidgetTester tester) {
  final double viewWidth =
      tester.view.physicalSize.width / tester.view.devicePixelRatio;
  return StickerPanelMetrics.gridCellSide(
    math.min(viewWidth, Layout.maxWidthSheet),
  );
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
    final File file = File('${tmp.path}/big.png')..writeAsBytesSync(_png(1024, 1024));
    final StickerPack pack = StickerPack(
      id: 'pack-local',
      name: 'حزمة',
      stickers: <StickerItem>[
        StickerItem(id: 'local-0', path: file.path, localFilePath: file.path),
      ],
    );
    await pump(tester, pack);

    // التوقع من مقاس الرسم الفعلي × DPR، مش من ثابت قديم: البلاطة بقت
    // `StickerPanelMetrics.gridCellSide(width)`، والثابت القديم
    // (`Sizes.stickerTileMin`) بقاله زمن مش اللي بيترسم — والتست كان بيقيس
    // رقم قديم ويفشل على كود سليم.
    // البلاطات بس: أيقونة الحزمة في شريط التابات بقت هي كمان `ResizeImage`
    // (٢٨dp)، فلفّ كل `Image` في الشجرة كان بيقيسها بمقاس البلاطة ويقع.
    final Finder tiles = find.byWidgetPredicate((Widget w) =>
        w.key is ValueKey<String> &&
        (w.key! as ValueKey<String>).value.startsWith('sticker_tile_'));
    final Iterable<Image> images = tester.widgetList<Image>(
      find.descendant(of: tiles, matching: find.byType(Image)),
    );
    final Image layoutProbe = images.first;
    final int expected = (layoutProbe.width! * 3).round();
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
    // مقاس الرسم = نفس اللي الإنتاج بيحسبه (`gridCellSide`)، مش رقم ثابت
    // قديم ولا `greaterThan(0)` (بلاطة بعرض ١dp كانت هتعدّي).
    expect(first.width, tileSide(tester));
  });

  testWidgets('المقاس ثابت مهما كانت كثافة الشاشة النسبية', (tester) async {
    final File file = File('${tmp.path}/big2.png')..writeAsBytesSync(_png(1024, 1024));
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
    expect(resized.width, image.width!.round());
    expect(image.width, tileSide(tester));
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

  testWidgets('ملصق مش مربع (٥١٢×٢٥٦) بيتفك بنسبته — مش بيتفعص مربع', (tester) async {
    final File file = File('${tmp.path}/wide.png')
      ..writeAsBytesSync(_png(512, 256));
    final StickerPack pack = StickerPack(
      id: 'pack-wide',
      name: 'حزمة',
      stickers: <StickerItem>[
        StickerItem(id: 'wide-0', path: file.path, localFilePath: file.path),
      ],
    );
    await pump(tester, pack);
    // الحزمة المدمجة بتاخد التاب الأول، فبنفتح تاب حزمتنا الأول.
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-wide')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // بلاطة الملصق بعينها (الشيت بيرسم حزم مدمجة كمان، فأول `Image` مش هو).
    final Finder tile = find.descendant(
      of: find.byKey(const ValueKey<String>('sticker_tile_wide-0')),
      matching: find.byType(Image),
    );
    final Image image = tester.widget<Image>(tile.first);
    final ResizeImage resized = image.image as ResizeImage;
    // `cacheWidth`+`cacheHeight` بيدخلوا `ResizeImage` بالوضع الافتراضي
    // `exact` (زي `BoxFit.fill`): ٥١٢×٢٥٦ بيتفك ٢١٦×٢١٦، وبعدين
    // `BoxFit.contain` بيرسم المربع ده في مربع البلاطة — الملصق يطلع مضغوط.
    // `fit` بيقصّر الضلع الكبير بس، فالنسبة ٢:١ بتفضل.
    expect(resized.policy, ResizeImagePolicy.fit,
        reason: 'exact بيفك الملصق مش المربع كمربع — ده اللي بيفعصه');
    expect(resized.width, resized.height,
        reason: 'المربع اللي بنفك جواه هو مقاس البلاطة');
    // ومفيش أي بلاطة راجعة لوضع `exact` (ده اللي `cacheWidth`/`cacheHeight`
    // بيعملوه من غير ما تقدر تختار السياسة).
    for (final Image img in tester.widgetList<Image>(find.byType(Image))) {
      final ImageProvider provider = img.image;
      if (provider is! ResizeImage) continue;
      expect(provider.policy, isNot(ResizeImagePolicy.exact));
    }
    // والشكل في الشاشة ما اتغيّرش.
    expect(image.fit, BoxFit.contain);
    expect(image.width, tileSide(tester));
  });

  test('assetDecoded بيفك بحجم الرسم × كثافة الشاشة', () {
    final ImageProvider p = assetDecoded(
      'assets/stickers/fluent/approve_01.webp',
      logicalWidth: 28,
      devicePixelRatio: 3,
    );
    expect(p, isA<ResizeImage>());
    final ResizeImage r = p as ResizeImage;
    expect(r.width, 84);
    expect(r.height, 84);
    expect(r.policy, ResizeImagePolicy.fit);
  });

  testWidgets('شاشة معاينة الحزمة بتفك البلاطات بحجم البلاطة مش بحجم الأصل',
      (WidgetTester tester) async {
    // أصل مدمج حقيقي: الشاشة كانت بترسم `Image.asset` مباشرة، فملصق
    // ٥١٢×٥١٢ كان بيتفك كامل لبلاطة ~٨٥dp.
    tester.view.physicalSize = const Size(1236, 2745);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final StickerPack pack = StickerPack(
      id: 'builtin-fluent',
      name: 'Fluent',
      stickers: <StickerItem>[
        const StickerItem(
          id: 'approve_01',
          path: 'assets/stickers/fluent/approve_01.webp',
        ),
      ],
    );
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: StickerPackPreviewScreen(pack: pack),
      ),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final List<ResizeImage> resized = tester
        .widgetList<Image>(find.byType(Image))
        .map((Image i) => i.image)
        .whereType<ResizeImage>()
        .toList();
    expect(resized, isNotEmpty,
        reason: 'بلاطة المعاينة لسه بتفك الأصل بحجمه الكامل');
    expect(resized.first.width, lessThan(512 * 3),
        reason: 'الفك لازم يكون بحجم البلاطة × DPR مش بحجم الملف');
    expect(resized.first.width, inInclusiveRange(200, 300));
  });
}
