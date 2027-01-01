import 'dart:typed_data';

import 'package:flutter/material.dart';
// `show MethodChannel` بس: استيراد الملف كله بيخلي `dart:typed_data`
// زايد (Uint8List موجود في الاتنين) وده بيزوّد عدّاد التحليل.
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// هيدر WebP مضغوط بفقد (VP8).
Uint8List _lossy(int width, int height) {
  final bytes = Uint8List(48);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8 '.codeUnits);
  bytes[23] = 0x9D;
  bytes[24] = 0x01;
  bytes[25] = 0x2A;
  bytes[26] = width & 0xFF;
  bytes[27] = (width >> 8) & 0x3F;
  bytes[28] = height & 0xFF;
  bytes[29] = (height >> 8) & 0x3F;
  return bytes;
}

/// هيدر WebP من غير فقد (VP8L).
Uint8List _lossless(int width, int height) {
  final bytes = Uint8List(48);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8L'.codeUnits);
  bytes[20] = 0x2F;
  final bits = (width - 1) | ((height - 1) << 14);
  bytes[21] = bits & 0xFF;
  bytes[22] = (bits >> 8) & 0xFF;
  bytes[23] = (bits >> 16) & 0xFF;
  bytes[24] = (bits >> 24) & 0xFF;
  return bytes;
}

/// هيدر WebP ممتد (VP8X) — اللي بيتكتب للمتحرك وذو الشفافية.
Uint8List _extended(int width, int height, {bool animated = false}) {
  final bytes = Uint8List(48);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8X'.codeUnits);
  bytes[20] = animated ? 0x02 : 0x00;
  final w = width - 1;
  final h = height - 1;
  bytes[24] = w & 0xFF;
  bytes[25] = (w >> 8) & 0xFF;
  bytes[26] = (w >> 16) & 0xFF;
  bytes[27] = h & 0xFF;
  bytes[28] = (h >> 8) & 0xFF;
  bytes[29] = (h >> 16) & 0xFF;
  return bytes;
}

/// خدمة استيراد وهمية: بتسجّل إن زرار الاستيراد وصل للمسار فعلًا.
class _RecordingImportService extends StickerImportService {
  int picked = 0;

  @override
  Future<List<StickerCandidate>?> pickCandidates() async {
    picked++;
    return null;
  }
}

void main() {
  group('قراءة هيدر WebP', () {
    test('VP٨: العرض والطول من الهيدر', () {
      final info = parseWebpHeader(_lossy(512, 384))!;
      expect(info.width, 512);
      expect(info.height, 384);
      expect(info.animated, isFalse);
    });

    test('VP٨L: العرض والطول من ١٤ بت', () {
      final info = parseWebpHeader(_lossless(160, 90))!;
      expect(info.width, 160);
      expect(info.height, 90);
    });

    test('VP٨X: الأبعاد + علامة المتحرك', () {
      final still = parseWebpHeader(_extended(300, 200))!;
      expect(still.width, 300);
      expect(still.height, 200);
      expect(still.animated, isFalse);

      final moving = parseWebpHeader(_extended(300, 200, animated: true))!;
      expect(moving.animated, isTrue);
    });

    test('ملف مش WebP بيرجع null', () {
      final png = Uint8List(48)
        ..setRange(0, 8, <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      expect(parseWebpHeader(png), isNull);
      expect(parseWebpHeader(Uint8List(10)), isNull);
    });

    test('هيدر ناقص أو مقطوع بيرجع null', () {
      final truncated = Uint8List.fromList(_lossy(100, 100).sublist(0, 20));
      expect(parseWebpHeader(truncated), isNull);
    });
  });

  group('التحقق قبل الرفع', () {
    test('ملف سليم بيعدّي', () {
      final bytes = _lossy(512, 512);
      final result = validateSticker(bytes: bytes, size: stickerMaxBytes - 1);
      expect(result.passed, isTrue);
      expect(result.width, 512);
      expect(result.height, 512);
    });

    test('مش WebP بيترفض بالبصمة حتى لو اسمه .webp', () {
      final jpeg = Uint8List(64)..setRange(0, 3, <int>[0xFF, 0xD8, 0xFF]);
      final result = validateSticker(bytes: jpeg, size: 1024);
      expect(result.reason, StickerRejectReason.notWebp);
    });

    test('أقل من ١٠٠ كيلوبايت ومقاس ٥١٢×٥١٢ يعدّي', () {
      final result = validateSticker(
        bytes: _lossy(512, 512),
        size: stickerMaxBytes - 1,
      );
      expect(result.passed, isTrue);
    });

    test('١٠٠ كيلوبايت بالظبط أو أكتر بيتـرفض', () {
      expect(
        validateSticker(bytes: _lossy(512, 512), size: stickerMaxBytes).reason,
        StickerRejectReason.tooLarge,
      );
      expect(
        validateSticker(bytes: _lossy(512, 512), size: stickerMaxBytes + 1)
            .reason,
        StickerRejectReason.tooLarge,
      );
    });

    test('أي أبعاد غير ٥١٢×٥١٢ بالظبط بتترفض', () {
      expect(
        validateSticker(bytes: _lossy(513, 512), size: 1024).reason,
        StickerRejectReason.tooBig,
      );
      expect(
        validateSticker(bytes: _lossy(512, 511), size: 1024).reason,
        StickerRejectReason.tooBig,
      );
    });

    test('أيقونة الحزمة ٩٦×٩٦ وأقل من ٥٠ كيلوبايت فقط', () {
      expect(
        validateStickerTray(bytes: _lossy(96, 96), size: 49999),
        isTrue,
      );
      expect(
        validateStickerTray(bytes: _lossy(96, 96), size: stickerTrayMaxBytes),
        isFalse,
      );
      expect(
        validateStickerTray(bytes: _lossy(512, 512), size: 1000),
        isFalse,
      );
    });

    test('ملف فاضي بيترفض', () {
      expect(
        validateSticker(bytes: Uint8List(0), size: 0).reason,
        StickerRejectReason.empty,
      );
    });
  });

  group('ترتيب مواضع الملصقات', () {
    test('حذف أول أو وسط صف من 0،1،2 وبعدها الإضافة تستخدم 3', () {
      for (final removeIndex in <int>[0, 1]) {
        final stickers = <StickerItem>[
          const StickerItem(id: 'a', path: 'a.webp', position: 0),
          const StickerItem(id: 'b', path: 'b.webp', position: 1),
          const StickerItem(id: 'c', path: 'c.webp', position: 2),
        ]..removeAt(removeIndex);

        expect(
          nextStickerPosition(stickers),
          3,
          reason: 'بعد حذف الموضع ${removeIndex == 0 ? 0 : 1}',
        );
      }
    });

    test('الإضافة بعد فجوة حذف تستخدم أعلى موضع + 1', () {
      final stickers = <StickerItem>[
        const StickerItem(id: 'a', path: 'a.webp', position: 0),
        const StickerItem(id: 'c', path: 'c.webp', position: 2),
      ];
      expect(nextStickerPosition(stickers), 3);
    });
  });

  group('الترتيب والأسماء والمسارات', () {
    test('الترتيب طبيعي: ٢ قبل ١٠', () {
      final names = <String>[
        'sticker10.webp',
        'sticker2.webp',
        'sticker1.webp',
        'Sticker20.webp',
      ]..sort(naturalCompare);
      expect(names, <String>[
        'sticker1.webp',
        'sticker2.webp',
        'sticker10.webp',
        'Sticker20.webp',
      ]);
    });

    test('الاسم العربي بيتحول لاسم آمن مش لشرطات', () {
      expect(stickerFileBase('ملصق جميل.webp'), 'sticker');
      expect(stickerFileBase('cat wave.webp'), 'cat_wave');
      expect(stickerFileBase('a/b/c_01.webp'), 'c_01');
    });

    test('التكرار بيتفرّق بأرقام', () {
      final names = stickerFileNames(<String>[
        'sticker.webp',
        'ملصق.webp',
        'STICKER.webp',
      ]);
      expect(names, <String>['sticker', 'sticker_2', 'STICKER_3']);
    });

    test('المسار: مجلد المستخدم ثم الباكت ثم الملف', () {
      final path = stickerPath(uid: 'u1', packId: 'p1', fileName: 'cat_1');
      expect(path, 'u1/p1/cat_1.webp');
      expect(path.split('/').length, 3);
    });

    test('سقف عدد الملصقات في الحزمة ١٢٠', () {
      expect(packSizeError(0), isNull);
      expect(packSizeError(stickerMaxPackFiles), isNull);
      final over = packSizeError(stickerMaxPackFiles + 1);
      expect(over, isNotNull);
      expect(over!.contains('١٢٠'), isTrue);
      expect(over.contains('١٢١'), isTrue);
    });

    test('اسم الباكت بيتقصّر على ٦٠', () {
      expect(normalizePackName('  ملصقاتي  '), 'ملصقاتي');
      expect(normalizePackName('   '), '');
      final long = normalizePackName('a' * 80);
      expect(long.length, 60);
    });
  });

  group('الرسالة النهائية', () {
    test('عدد مضاف وعدد مرفوض', () {
      final text = importSummary(
        added: 12,
        rejected: 3,
        reasons: const <StickerRejectReason, int>{
          StickerRejectReason.tooLarge: 2,
          StickerRejectReason.notWebp: 1,
        },
      );
      expect(text.startsWith('اتضاف ١٢ ملصق، واترفض ٣'), isTrue);
      expect(
        text.contains(
          'حجم الملصق أكبر من المسموح (١٠٠ كيلوبايت للثابت، '
          '٥٠٠ كيلوبايت للمتحرك): ٢',
        ),
        isTrue,
      );
      expect(text.contains('مش WebP'), isTrue);
    });

    test('من غير رفض: سطر واحد', () {
      expect(
        importSummary(
          added: 5,
          rejected: 0,
          reasons: const <StickerRejectReason, int>{},
        ),
        'اتضاف ٥ ملصق، واترفض ٠',
      );
    });
  });

  group('الشيت', _sheetTests);
}

void _sheetTests() {
  testWidgets('شيت الملصقات بيعرض الحزمة المدمجة من غير أي باكت سيرفر',
      (tester) async {
    // قناة إعدادات النظام: من غير رد، `StickerFileAccess.ensure` بيستنى
    // مهلة ٣ ثواني قبل ما يكمّل للاستيراد. الرد هنا نفس رد الجهاز.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/app_settings'),
      (MethodCall call) async =>
          call.method == 'needsStoragePermission' ? false : null,
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('messenger/app_settings'),
        null,
      );
    });

    final importService = _RecordingImportService();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StickerPickerSheet(
            store: StickerStore(),
            importService: importService,
          ),
        ),
      ),
    );
    // الحزمة بتتقرا من الأصول (AssetManifest) — كام إطار لحد ما توصل.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    await tester.pumpAndSettle();
    final importButton =
        find.byKey(const ValueKey<String>('sticker_import_button'));
    expect(importButton, findsOneWidget);
    expect(tester.widget<TextButton>(importButton).onPressed, isNotNull);

    // الحزمة المدمجة موجودة: شبكة ملصقات، ومفيش رسالة «مفيش ملصقات».
    expect(find.byType(GridView), findsOneWidget);
    expect(find.textContaining('مفيش ملصقات'), findsNothing);
    expect(find.byType(Image), findsWidgets);

    // الضغط بيوصل للاستيراد فعلًا — مش زرار ميت.
    await tester.tap(importButton);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(importService.picked, 1);
    // سناك بار «مفيش ملفات اتختارت» بيقفل بمهلته، فبنسيبه يخلص.
    await tester.pump(const Duration(seconds: 5));
  });

  test('حزمة Fluent موجودة في أصول التطبيق ومتقراه', () async {
    final keys = await BuiltinStickers.available();
    expect(keys, isNotEmpty);
    expect(keys.every((k) => k.startsWith(BuiltinStickers.assetDir)), isTrue);
    final pack = BuiltinStickers.pack(keys);
    expect(pack.id, BuiltinStickers.packId);
    expect(pack.stickers.length, keys.length);
  });

  test('مسار الملصق المدمج بيتعرف وبياخد باكت الحزمة', () {
    expect(
      BuiltinStickers.isBuiltinPath('assets/stickers/fluent/a.webp'),
      isTrue,
    );
    expect(BuiltinStickers.isBuiltinPath('uid/pack/a.webp'), isFalse);
    expect(
      BuiltinStickers.packIdForPath('assets/stickers/fluent/a.webp'),
      BuiltinStickers.packId,
    );
    expect(
      BuiltinStickers.packIdForPath('uid-1/pack-2/a.webp'),
      'pack-2',
    );
  });

  testWidgets('الدوس على ملصق مدمج بيرجّع مساره من الأصول', (tester) async {
    StickerItem? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                picked = await showModalBottomSheet<StickerItem>(
                  context: context,
                  builder: (_) => StickerPickerSheet(store: StickerStore()),
                );
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(GridView), findsOneWidget);
    // أول خلية في الشبكة بقت بلاطة «إنشاء ملصق» (مفتاحها `sticker_create_tile`)،
    // فبندوس على أول ملصق حقيقي مش على أول InkWell في الشبكة.
    final cell = find
        .descendant(
          of: find.byType(GridView),
          matching: find.byWidgetPredicate(
            (Widget widget) =>
                widget is InkWell && '${widget.key}'.contains('sticker_tile_'),
          ),
        )
        .first;
    await tester.tap(cell);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(picked, isNotNull);
    expect(picked!.path.startsWith(BuiltinStickers.assetDir), isTrue);
  });
}
