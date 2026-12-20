import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

void main() {
  group('قراءة هيدر WebP', () {
    test('VP8: العرض والطول من الهيدر', () {
      final info = parseWebpHeader(_lossy(512, 384))!;
      expect(info.width, 512);
      expect(info.height, 384);
      expect(info.animated, isFalse);
    });

    test('VP8L: العرض والطول من 14 بت', () {
      final info = parseWebpHeader(_lossless(160, 90))!;
      expect(info.width, 160);
      expect(info.height, 90);
    });

    test('VP8X: الأبعاد + علامة المتحرك', () {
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
      final result = validateSticker(bytes: bytes, size: 400 * 1024);
      expect(result.passed, isTrue);
      expect(result.width, 512);
      expect(result.height, 512);
    });

    test('مش WebP بيترفض بالبصمة حتى لو اسمه .webp', () {
      final jpeg = Uint8List(64)..setRange(0, 3, <int>[0xFF, 0xD8, 0xFF]);
      final result = validateSticker(bytes: jpeg, size: 1024);
      expect(result.reason, StickerRejectReason.notWebp);
    });

    test('أكبر من 512 كيلوبايت بيترفض', () {
      final result = validateSticker(
        bytes: _lossy(200, 200),
        size: stickerMaxBytes + 1,
      );
      expect(result.reason, StickerRejectReason.tooLarge);

      final atLimit = validateSticker(
        bytes: _lossy(200, 200),
        size: stickerMaxBytes,
      );
      expect(atLimit.passed, isTrue);
    });

    test('أكبر من 512 بكسل في أي بعد بيترفض', () {
      expect(
        validateSticker(bytes: _lossy(513, 100), size: 1024).reason,
        StickerRejectReason.tooBig,
      );
      expect(
        validateSticker(bytes: _lossy(100, 513), size: 1024).reason,
        StickerRejectReason.tooBig,
      );
    });

    test('ملف فاضي بيترفض', () {
      expect(
        validateSticker(bytes: Uint8List(0), size: 0).reason,
        StickerRejectReason.empty,
      );
    });
  });

  group('الترتيب والأسماء والمسارات', () {
    test('الترتيب طبيعي: 2 قبل 10', () {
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
      expect(over!.contains('$stickerMaxPackFiles'), isTrue);
      expect(over.contains('121'), isTrue);
    });

    test('اسم الباكت بيتقصّر على 60', () {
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
      expect(text.startsWith('اتضاف 12 ملصق، واترفض 3'), isTrue);
      expect(text.contains('أكبر من 512 كيلوبايت: 2'), isTrue);
      expect(text.contains('مش WebP'), isTrue);
    });

    test('من غير رفض: سطر واحد', () {
      expect(
        importSummary(
          added: 5,
          rejected: 0,
          reasons: const <StickerRejectReason, int>{},
        ),
        'اتضاف 5 ملصق، واترفض 0',
      );
    });
  });

  group('الشيت', _sheetTests);
}

void _sheetTests() {
  testWidgets('شيت الملصقات فيه زرار استيراد وحالة فاضية مفهومة',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StickerPickerSheet(store: StickerStore()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('استيراد'), findsOneWidget);
    expect(find.textContaining('مفيش ملصقات'), findsOneWidget);
  });


  group('الاستيراد من بايتات (مسار الويب)', () {
    test('مرشح بالبايتات: بصمة سليمة بتعدّي', () async {
      final bytes = _lossy(120, 120);
      final check = await StickerImportService.checkCandidate(
        StickerCandidate(name: 'a.webp', bytes: bytes, size: bytes.length),
      );
      expect(check, isNotNull);
      expect(check!.passed, isTrue);
      expect(check.width, 120);
    });

    test('مرشح بالبايتات: مش WebP بيترفض بالبصمة', () async {
      final png = Uint8List(64)
        ..setRange(0, 8, <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
      final check = await StickerImportService.checkCandidate(
        StickerCandidate(name: 'a.png', bytes: png, size: png.length),
      );
      expect(check!.reason, StickerRejectReason.notWebp);
    });

    test('مرشح بالبايتات: أكبر من 512 كيلوبايت بيترفض', () async {
      final big = Uint8List(stickerMaxBytes + 10);
      big.setRange(0, 4, 'RIFF'.codeUnits);
      big.setRange(8, 12, 'WEBP'.codeUnits);
      big.setRange(12, 16, 'VP8 '.codeUnits);
      big[23] = 0x9D;
      big[24] = 0x01;
      big[25] = 0x2A;
      big[26] = 100;
      big[28] = 100;
      final check = await StickerImportService.checkCandidate(
        StickerCandidate(name: 'big.webp', bytes: big, size: big.length),
      );
      expect(check!.reason, StickerRejectReason.tooLarge);
    });

    test('مرشح بملف على القرص: نفس القواعد', () async {
      final dir = await Directory.systemTemp.createTemp('sticker_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/cat.webp');
      await file.writeAsBytes(_lossy(64, 64));
      final check = await StickerImportService.checkCandidate(
        StickerCandidate(
          name: 'cat.webp',
          file: file,
          size: await file.length(),
        ),
      );
      expect(check!.passed, isTrue);
      expect(check.width, 64);
    });

    test('مرشح من غير بايتات ولا ملف = مش مقروء', () async {
      final check = await StickerImportService.checkCandidate(
        const StickerCandidate(name: 'x.webp', size: 10),
      );
      expect(check, isNull);
    });
  });
}
