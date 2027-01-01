import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/data/sticker_import.dart'
    show parseWebpHeader, stickerMaxBytes;
import 'package:messenger/data/stickers/local_sticker_upload.dart';
import 'package:messenger/data/wastickers_import_service.dart'
    show prepareStickerWebpForUpload;
import 'package:messenger/features/chat/sticker_editor_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List _webpWithSize(int size) {
  final Uint8List bytes = Uint8List(size);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8X'.codeUnits);
  bytes[24] = 0xFF;
  bytes[25] = 0x01;
  bytes[27] = 0xFF;
  bytes[28] = 0x01;
  return bytes;
}

/// «إنشاء ملصق»: القص والحفظ لازم يوصلوا ملصق حقيقي في حزمة «ملصقاتي»،
/// والحزمة دي هي نفسها اللي شيت الملصقات بيقرا منها — مش عرض في المحرّر بس.
class _FakeSink implements StickerPackSink {
  final List<String> calls = <String>[];
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
  Uint8List? stickerBytes;
  String? contentType;
  String? stickerPath;
  String? attachedUser;
  String packId = 'pack-1';
  bool failUpload = false;

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    calls.add('createPack:$ownerId:$name');
    return packId;
  }

  @override
  Future<void> setTray({
    required String packId,
    required String path,
    required Uint8List bytes,
  }) async {
    calls.add('setTray');
  }

  @override
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  }) async {
    calls.add('upload:$path');
    stickerPath = path;
    if (failUpload) throw StateError('upload failed');
    stickerBytes = bytes;
    this.contentType = contentType;
  }

  @override
  Future<void> insertStickers({
    required List<Map<String, dynamic>> rows,
  }) async {
    calls.add('insert:${rows.length}');
    this.rows.addAll(rows);
  }

  @override
  Future<void> attachPack({
    required String userId,
    required String packId,
  }) async {
    calls.add('attach:$userId:$packId');
    attachedUser = userId;
  }

  @override
  Future<void> deletePack({required String packId}) async {
    calls.add('deletePack');
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {}
}

class _FakeStore extends StickerStore {
  _FakeStore(this.packs);

  List<StickerPack> packs;

  @override
  Future<List<StickerPack>> installedPacks() async => packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('حد WebP: ملف قريب من السقف يعدّي، والمساوي له يترفض', () async {
    final Uint8List? nearLimit = await prepareStickerWebpForUpload(
      Uint8List(1),
      converter: (_) async => _webpWithSize(stickerMaxBytes - 1),
    );
    expect(nearLimit, hasLength(stickerMaxBytes - 1));
    expect(parseWebpHeader(nearLimit!)?.width, 512);

    final Uint8List? atLimit = await prepareStickerWebpForUpload(
      Uint8List(1),
      converter: (_) async => _webpWithSize(stickerMaxBytes),
    );
    expect(atLimit, isNull);
  });

  test('مفتاح كاش الرفع مختلف بين حسابين', () {
    final keysA = LocalStickerUpload.cacheKeysFor(
      userId: 'user-a',
      packKey: 'local-pack',
      fileName: 'sticker.webp',
    );
    final keysB = LocalStickerUpload.cacheKeysFor(
      userId: 'user-b',
      packKey: 'local-pack',
      fileName: 'sticker.webp',
    );
    expect(keysA.path, isNot(keysB.path));
    expect(keysA.pack, isNot(keysB.pack));
  });

  test('مستطيل القص يفضل جوه الصورة بعد التحريك والتصغير', () {
    const Size image = Size(2048, 1024);
    final Offset moved = StickerCropGeometry.clampOffset(
      image: image,
      view: 360,
      zoom: 3,
      offset: const Offset(9000, -9000),
    );
    final Offset zoomedOut = StickerCropGeometry.clampOffset(
      image: image,
      view: 360,
      zoom: 1,
      offset: moved,
    );
    final Rect crop = StickerCropGeometry.sourceRect(
      image: image,
      view: 360,
      zoom: 1,
      offset: zoomedOut,
    );
    expect(crop.left, greaterThanOrEqualTo(0));
    expect(crop.top, greaterThanOrEqualTo(0));
    expect(crop.right, lessThanOrEqualTo(image.width));
    expect(crop.bottom, lessThanOrEqualTo(image.height));
  });

  // على الويب مفيش `File`: المتصفح بيرجّع بايتات بس. قبل كده «إنشاء ملصق
  // من صورة» كان بيقف على «مش قادر أجهّز الصورة» لأن المحرّر بياخد ملف.
  testWidgets('إنشاء ملصق من بايتات (الويب) بيفكّ الصورة ويسمح بالحفظ',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final Uint8List png = File('test/fixtures/pink.png').readAsBytesSync();
    final _FakeSink sink = _FakeSink();

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: StickerEditorScreen(
        bytes: png,
        sink: sink,
        ownerId: 'u1',
        store: _FakeStore(<StickerPack>[]),
        imageConverter: (_) async => _webpWithSize(4096),
      ),
    ));
    final Finder saveButton =
        find.byKey(const ValueKey<String>('sticker-save'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      final dynamic w = tester.widget(saveButton);
      if (w.onPressed != null) break;
    }
    final dynamic finalW = tester.widget(saveButton);
    expect(finalW.onPressed, isNotNull,
        reason: 'المحرّر ما فكّش الصورة من البايتات');
    expect(find.text('مش قادر أقرا الصورة دي.'), findsNothing);
  });

  testWidgets('لو WebP مش هينزل تحت الحد بتظهر رسالة قبل الإنشاء',
      (tester) async {
    final _FakeSink sink = _FakeSink();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: StickerEditorScreen(
        image: File('test/fixtures/pink.png'),
        sink: sink,
        ownerId: 'u1',
        store: _FakeStore(<StickerPack>[]),
        imageConverter: (_) async => _webpWithSize(stickerMaxBytes),
      ),
    ));
    // الصورة بتتحمّل بـI/O حقيقي، فبنستنى لحد ما زرار الحفظ يبقى مفعّل
    // بدل ما نفترض مدة ثابتة. الشرط هو نفس شرط الزر في الكود (_image != null).
    final Finder saveButton =
        find.byKey(const ValueKey<String>('sticker-save'));
    for (var i = 0; i < 30; i++) {
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pump();
      final dynamic w = tester.widget(saveButton);
      if (w.onPressed != null) break;
    }
    final dynamic finalW = tester.widget(saveButton);
    expect(finalW.onPressed, isNotNull,
        reason: 'زرار الحفظ فضل مقفول — الصورة ما اتحمّلتش');

    await tester.tap(saveButton);
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    expect(find.text('الصورة كبيرة ومقدرناش نضغطها للحجم المطلوب.'),
        findsOneWidget);
    expect(sink.calls, isEmpty);
  });

  testWidgets('إنشاء ملصق بيحوّل الناتج لـWebP قبل الرفع', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _FakeSink sink = _FakeSink();
    final _FakeStore store = _FakeStore(<StickerPack>[]);
    // مخرجات WebP الاصطناعية مطابقة لقاعدة 512×512 و<100KB.
    final Uint8List webp = _webpWithSize(4096);
    Uint8List? renderedPng;

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () {
              Navigator.of(context).push<CreatedSticker>(
                MaterialPageRoute<CreatedSticker>(
                  builder: (_) => StickerEditorScreen(
                    image: File('test/fixtures/pink.png'),
                    sink: sink,
                    ownerId: 'u1',
                    store: store,
                    imageConverter: (Uint8List bytes) async {
                      renderedPng = bytes;
                      return webp;
                    },
                  ),
                ),
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.runAsync(() async {
      await tester.tap(find.text('افتح'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('إنشاء ملصق'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    expect(sink.calls, contains('createPack:u1:ملصقاتي'));
    expect(sink.rows, hasLength(1));
    expect(sink.rows.single['pack_id'], 'pack-1');
    expect(sink.rows.single['path'], startsWith('u1/pack-1/'));
    expect(sink.rows.single['path'], endsWith('.webp'));
    expect(sink.attachedUser, 'u1');
    expect(sink.contentType, 'image/webp');
    expect(parseWebpHeader(sink.stickerBytes!), isNotNull);
    expect(sink.stickerBytes, orderedEquals(webp));
    expect(find.byKey(const ValueKey<String>('sticker-save')), findsNothing);

    await tester.runAsync(() async {
      final ui.Codec codec = await ui.instantiateImageCodec(renderedPng!);
      final ui.FrameInfo frame = await codec.getNextFrame();
      expect(frame.image.width, StickerEditorScreen.outputSize);
      expect(frame.image.height, StickerEditorScreen.outputSize);
      frame.image.dispose();
      codec.dispose();
    });
  });

  testWidgets('فشل الرفع بيشيل الحزمة الجديدة وما بيسيبش ملصق', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _FakeSink sink = _FakeSink()..failUpload = true;
    final _FakeStore store = _FakeStore(<StickerPack>[]);
    // مخرجات WebP الاصطناعية مطابقة لقاعدة 512×512 و<100KB.
    final Uint8List webp = _webpWithSize(4096);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () {
              Navigator.of(context).push<CreatedSticker>(
                MaterialPageRoute<CreatedSticker>(
                  builder: (_) => StickerEditorScreen(
                    image: File('test/fixtures/pink.png'),
                    sink: sink,
                    ownerId: 'u1',
                    store: store,
                    imageConverter: (_) async => webp,
                  ),
                ),
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.runAsync(() async {
      await tester.tap(find.text('افتح'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // الحزمة اتعملت في النداء ده والملصق فشل: بتتشال، ومفيش صف ملصق.
    expect(sink.calls, contains('createPack:u1:ملصقاتي'));
    expect(sink.calls, contains('deletePack'));
    expect(sink.calls, isNot(contains('insert:1')));
    expect(sink.rows, isEmpty);
    expect(sink.attachedUser, isNull);
    expect(find.text('مقدرناش نحفظ الملصق. جرّب تاني.'), findsOneWidget);
  });

  testWidgets('الحزمة اللي اتحفظت بيلاقيها شيت الملصقات', (tester) async {
    final StickerPack pack = StickerPack(
      id: 'pack-1',
      name: 'ملصقاتي',
      stickers: const <StickerItem>[
        StickerItem(id: 's1', path: 'u1/pack-1/1.webp'),
      ],
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
          body: StickerPickerSheet(store: _FakeStore(<StickerPack>[pack]))),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // أسماء الحزم بتظهر في tooltip برّة الحزمة (التاب نفسه صورة).
    expect(find.byTooltip('ملصقاتي', skipOffstage: false), findsWidgets);
  });
}
