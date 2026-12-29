import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:messenger/data/wastickers.dart';
import 'package:messenger/data/wastickers_import_service.dart';

Uint8List _webp(int width, int height, {int size = 128}) {
  final bytes = Uint8List(size < 48 ? 48 : size);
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

Uint8List _png() {
  final bytes = Uint8List(64);
  bytes.setRange(0, 8, <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  return bytes;
}

Uint8List _zip(Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((name, bytes) {
    archive.addFile(ArchiveFile.bytes(name, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// حزمة سليمة: ٣ ملصقات بترتيب معيّن + أيقونة.
Uint8List _validPack(
    {List<String> files = const <String>['zebra', 'apple', 'moon']}) {
  final entries = <String, List<int>>{
    'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
      'sticker_packs': <Map<String, Object?>>[
        <String, Object?>{
          'name': 'حزمة القطط',
          'publisher': 'أحمد',
          'tray_image_file': 'tray.webp',
          'stickers': <Map<String, Object?>>[
            for (var i = 0; i < files.length; i++)
              <String, Object?>{
                'image_file': '${files[i]}.webp',
                'emojis': <String>['e$i'],
              },
          ],
        },
      ],
    })),
    'tray.webp': _webp(96, 96),
  };
  for (final name in files) {
    entries['$name.webp'] = _webp(512, 512);
  }
  return _zip(entries);
}

/// سيرفر وهمي بيسجّل كل نداء بالترتيب — عشان الاختبار يتأكد إن مفيش صف
/// اتعمل قبل التحقق، وإن التراجع اشتغل.
class _FakeSink implements StickerPackSink {
  final List<String> calls = <String>[];
  final List<String> uploadedPaths = <String>[];
  final List<Uint8List> uploadedBytes = <Uint8List>[];
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];

  String? ownerId;
  String? packName;
  String? publisher;
  String? trayPath;
  String? trayPackId;
  String? attachedPackId;
  String? deletedPackId;
  List<String>? removedFiles;

  /// رقم الرفع اللي يفشل (0 = أول ملصق بعد الأيقونة)، أو -1.
  int failUploadAt = -1;

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    calls.add('createPack');
    this.ownerId = ownerId;
    packName = name;
    this.publisher = publisher;
    return 'pack-1';
  }

  @override
  Future<void> setTray({
    required String packId,
    required String path,
    required Uint8List bytes,
  }) async {
    calls.add('setTray');
    trayPath = path;
    trayPackId = packId;
    uploadedPaths.add(path);
    uploadedBytes.add(bytes);
  }

  @override
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  }) async {
    final index = uploadedPaths.length - 1;
    if (index == failUploadAt) {
      calls.add('uploadSticker:fail');
      throw StateError('upload failed');
    }
    calls.add('uploadSticker');
    uploadedPaths.add(path);
    uploadedBytes.add(bytes);
  }

  @override
  Future<void> insertStickers({
    required List<Map<String, dynamic>> rows,
  }) async {
    calls.add('insertStickers');
    this.rows.addAll(rows);
  }

  @override
  Future<void> attachPack({
    required String userId,
    required String packId,
  }) async {
    calls.add('attachPack');
    attachedPackId = packId;
  }

  @override
  Future<void> deletePack({required String packId}) async {
    calls.add('deletePack');
    deletedPackId = packId;
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {
    calls.add('removeFiles');
    removedFiles = paths;
  }
}

void main() {
  const uid = 'user-1';

  group('استيراد حزمة واتساب', () {
    test('حزمة سليمة: عدد الملصقات وترتيبها زي المانيفست', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(sink: sink);

      final outcome = await service.run(uid: uid, bytes: _validPack());

      expect(outcome.error, isNull);
      expect(outcome.added, 3);
      expect(outcome.packId, 'pack-1');

      // الحزمة اتعملت بالاسم والمؤلف من المانيفست ومالكها المستخدم.
      expect(sink.ownerId, uid);
      expect(sink.packName, 'حزمة القطط');
      expect(sink.publisher, 'أحمد');

      // الأيقونة في مجلد الحزمة زي patch_023.
      expect(sink.trayPath, '$uid/pack-1/tray.webp');
      expect(sink.trayPackId, 'pack-1');

      // الترتيب: نفس ترتيب المانيفست (zebra, apple, moon) — مش أبجدي.
      expect(sink.rows.length, 3);
      expect(
        sink.rows.map((r) => r['position']).toList(),
        <int>[0, 1, 2],
      );
      expect(
        sink.rows.map((r) => r['path']).toList(),
        <String>[
          '$uid/pack-1/zebra.webp',
          '$uid/pack-1/apple.webp',
          '$uid/pack-1/moon.webp',
        ],
      );
      expect(sink.rows.map((r) => r['emojis']).toList(),
          <String>['e0', 'e1', 'e2']);
      expect(sink.rows.every((r) => r['pack_id'] == 'pack-1'), isTrue);

      // النداءات بترتيبها: الحزمة، الأيقونة، الملصقات، الصفوف، التركيب.
      expect(sink.calls, <String>[
        'createPack',
        'setTray',
        'uploadSticker',
        'uploadSticker',
        'uploadSticker',
        'insertStickers',
        'attachPack',
      ]);
      expect(sink.attachedPackId, 'pack-1');
    });

    test('اسم الحزمة ممكن يتغيّر قبل الحفظ', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(sink: sink);
      await service.run(
        uid: uid,
        bytes: _validPack(),
        nameOverride: 'اسم من عندي',
      );
      expect(sink.packName, 'اسم من عندي');
    });

    test('ملصق اسمه tray مابيدوسش على مسار الأيقونة', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(sink: sink);
      final outcome = await service.run(
        uid: uid,
        bytes: _zip(<String, List<int>>{
          'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
            'sticker_packs': <Map<String, Object?>>[
              <String, Object?>{
                'name': 'حزمة',
                'publisher': 'أحمد',
                'tray_image_file': 'tray-icon.webp',
                'stickers': <Map<String, Object?>>[
                  <String, Object?>{'image_file': 'tray.webp'},
                  <String, Object?>{'image_file': 'cat.webp'},
                ],
              },
            ],
          })),
          'tray-icon.webp': _webp(96, 96),
          'tray.webp': _webp(512, 512),
          'cat.webp': _webp(512, 512),
        }),
      );

      expect(outcome.error, isNull);
      expect(sink.trayPath, '$uid/pack-1/tray.webp');
      expect(sink.rows.first['path'], '$uid/pack-1/tray_2.webp');
      // مفيش مسارين متكررين — patch_023 فيه `unique (path)`.
      final paths = sink.rows.map((r) => r['path']).toList();
      expect(paths.toSet().length, paths.length);
    });

    test('PNG بيتحوّل لـWebP قبل الرفع، والناتج هو اللي بيترفع', () async {
      final sink = _FakeSink();
      final converted = _webp(512, 512, size: 4096);
      final convertedTray = _webp(96, 96, size: 4096);
      var conversionCalls = 0;
      final service = WastickersImportService(
        sink: sink,
        converter: (Uint8List bytes) async {
          conversionCalls++;
          expect(sniffImageKind(bytes), ImageKind.png);
          return conversionCalls == 1 ? converted : convertedTray;
        },
      );

      final pack = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.png',
          'stickers': <Object?>['one.png'],
        })),
        'tray.png': _png(),
        'one.png': _png(),
      });

      final outcome = await service.run(uid: uid, bytes: pack);
      expect(outcome.error, isNull);
      expect(conversionCalls, 2); // الملصق + الأيقونة
      // اللي اترفع هو ناتج التحويل (WebP)، مش الـPNG الأصلي.
      expect(sniffImageKind(sink.uploadedBytes.last), ImageKind.webp);
      expect(sink.uploadedBytes.last.length, converted.length);
    });
  });

  group('الرفض قبل أي كتابة', () {
    test('ملصق أكبر من ١٠٠ كيلوبايت: رسالة واضحة ومفيش أي صف', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(sink: sink);

      final pack = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['big.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'big.webp': _webp(512, 512, size: stickerMaxBytes),
      });

      final outcome = await service.run(uid: uid, bytes: pack);

      expect(outcome.error, isNotNull);
      expect(outcome.error, contains('big.webp'));
      expect(outcome.error, contains('١٠٠'));
      expect(outcome.added, 0);
      // مفيش حزمة نص مبنية: ولا نداء واحد للسيرفر.
      expect(sink.calls, isEmpty);
      expect(sink.rows, isEmpty);
    });

    test('مانيفست مكسور: مفيش حزمة نص مبنية', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(sink: sink);

      final pack = _zip(<String, List<int>>{
        'manifest.json': utf8.encode('{"sticker_packs": "not a list"'),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      });

      final outcome = await service.run(uid: uid, bytes: pack);

      expect(outcome.error, isNotNull);
      expect(sink.calls, isEmpty);
    });

    test('تحويل فاشل: رسالة واضحة ومفيش أي كتابة', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(
        sink: sink,
        converter: (Uint8List bytes) async => null,
      );

      final pack = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['one.png'],
        })),
        'tray.webp': _webp(96, 96),
        'one.png': _png(),
      });

      final outcome = await service.run(uid: uid, bytes: pack);

      expect(outcome.error, contains('one.png'));
      expect(sink.calls, isEmpty);
    });

    test('تحويل طلع أكبر من ١٠٠ كيلوبايت: مرفوض', () async {
      final sink = _FakeSink();
      final service = WastickersImportService(
        sink: sink,
        converter: (Uint8List bytes) async =>
            _webp(512, 512, size: stickerMaxBytes),
      );

      final pack = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['one.png'],
        })),
        'tray.webp': _webp(96, 96),
        'one.png': _png(),
      });

      final outcome = await service.run(uid: uid, bytes: pack);
      expect(outcome.error, isNotNull);
      expect(sink.calls, isEmpty);
    });
  });

  group('التراجع', () {
    test('فشل رفع في النص: الملفات والحزمة بيتشالوا', () async {
      final sink = _FakeSink()..failUploadAt = 1;
      final service = WastickersImportService(sink: sink);

      final outcome = await service.run(uid: uid, bytes: _validPack());

      expect(outcome.error, isNotNull);
      expect(outcome.added, 0);
      // مفيش صفوف ملصقات اتكتبت.
      expect(sink.calls.contains('insertStickers'), isFalse);
      expect(sink.rows, isEmpty);
      // التراجع: الملفات اللي اترفعت، وبعدين الحزمة.
      expect(sink.removedFiles, isNotNull);
      expect(sink.removedFiles, <String>[
        '$uid/pack-1/tray.webp',
        '$uid/pack-1/zebra.webp',
      ]);
      expect(sink.deletedPackId, 'pack-1');
      expect(sink.calls.sublist(sink.calls.length - 2),
          <String>['removeFiles', 'deletePack']);
    });
  });
}
