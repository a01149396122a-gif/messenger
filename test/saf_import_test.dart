import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:messenger/data/stickers/saf_import.dart';
import 'package:messenger/data/stickers/saf_import_channel.dart';
import 'package:messenger/data/stickers/saf_import_service.dart';
import 'package:messenger/data/wastickers.dart';
import 'package:messenger/data/wastickers_import_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// هيدر WebP ثابت (VP8).
Uint8List _still(int width, int height, {int size = 128}) {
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

/// هيدر WebP ممتد (VP8X) — اللي بيتكتب للمتحرك.
Uint8List _animated(int width, int height, {int size = 128}) {
  final bytes = Uint8List(size < 48 ? 48 : size);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8X'.codeUnits);
  bytes[20] = 0x02;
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

SafStickerFile _file(
  String name, {
  String? packId,
  String? packName,
  String? publisher,
  String? hash,
  int? width,
  int? height,
  bool animated = false,
  List<String> emojis = const <String>[],
  String? skipReason,
}) =>
    SafStickerFile(
      uri: 'content://test/$name',
      displayName: name,
      sizeBytes: 1024,
      width: width ?? 512,
      height: height ?? 512,
      animated: animated,
      contentHash: hash ?? 'hash-$name',
      packId: packId,
      packName: packName,
      publisher: publisher,
      emojis: emojis,
      skipReason: skipReason,
    );

class _FakeChannel extends StickerSafChannel {
  _FakeChannel(this.bytes);

  final Map<String, Uint8List> bytes;

  @override
  Future<Uint8List?> readBytes(String uri) async => bytes[uri];
}

class _FakeSink implements StickerPackSink {
  final List<String> calls = <String>[];
  final List<String> uploadedPaths = <String>[];
  final List<Uint8List> uploadedBytes = <Uint8List>[];
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
  String? packName;
  String? publisher;
  String? trayPath;
  String? attachedPackId;

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    calls.add('createPack');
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
    uploadedPaths.add(path);
    uploadedBytes.add(bytes);
  }

  @override
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  }) async {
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
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {
    calls.add('removeFiles');
  }
}

class _FakeLedger implements StickerHashLedger {
  _FakeLedger([Set<String>? initial]) : hashes = <String>{...?initial};

  final Set<String> hashes;

  @override
  Future<Set<String>> knownHashes() async => <String>{...hashes};

  @override
  Future<void> remember(Iterable<String> incoming) async {
    hashes.addAll(incoming);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('تجميع ملفات المجلد لحزم', () {
    test('بيانات الـEXIF بتعمل حزم بأسمائها ومؤلفيها', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('STK-1.webp', packId: 'p1', packName: 'قطط', publisher: 'سارة'),
          _file('STK-2.webp', packId: 'p1', packName: 'قطط', publisher: 'سارة'),
          _file('STK-3.webp', packId: 'p2', packName: 'كلاب', publisher: 'عمر'),
        ],
        folderName: 'WhatsApp Stickers',
      );

      expect(groups.map((g) => g.name).toList(), <String>['قطط', 'كلاب']);
      expect(groups.first.count, 2);
      expect(groups.first.publisher, 'سارة');
      expect(groups.last.count, 1);
    });

    test('ملف من غير EXIF بيتحسب في حزمة باسم المجلد', () {
      final groups = groupSafFiles(
        <SafStickerFile>[_file('a.webp'), _file('b.webp')],
        folderName: 'ملصقاتي',
      );

      expect(groups, hasLength(1));
      expect(groups.single.name, 'ملصقاتي');
      expect(groups.single.publisher, safDefaultPublisher);
      expect(groups.single.count, 2);
    });

    test('اسم المجلد الفاضي بيرجع الاسم الافتراضي', () {
      final groups = groupSafFiles(
        <SafStickerFile>[_file('a.webp')],
        folderName: '   ',
      );
      expect(groups.single.name, safScatteredPackName);
    });

    test('أيقونة ٩٦×٩٦ مش بتتحسب ملصق وبتتربط بحزمتها', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('STK-1.webp', packId: 'p1', packName: 'قطط'),
          _file('tray', packId: 'p1', packName: 'قطط', width: 96, height: 96),
        ],
        folderName: 'x',
      );

      expect(groups.single.count, 1);
      expect(groups.single.tray, isNotNull);
      expect(groups.single.tray!.displayName, 'tray');
    });

    test('نفس المحتوى بيتحسب مرة واحدة (تكرار جوه نفس الدفعة)', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('a.webp', hash: 'same'),
          _file('b.webp', hash: 'same'),
          _file('c.webp', hash: 'other'),
        ],
        folderName: 'x',
      );

      expect(groups.single.count, 2);
      expect(groups.single.duplicates, 1);
    });

    test('ملصق مستورد قبل كده بيتشال بالـhash', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('a.webp', hash: 'known'),
          _file('b.webp', hash: 'new'),
        ],
        folderName: 'x',
        knownHashes: <String>{'known'},
      );

      expect(groups.single.count, 1);
      expect(groups.single.stickers.single.displayName, 'b.webp');
      expect(groups.single.duplicates, 1);
    });

    test('ملف مستبعد من الأصل أو مش WebP بيتحسب متجاهل', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('a.webp'),
          _file('b.png'),
          _file('c.webp', skipReason: 'الملف مش مقروء'),
        ],
        folderName: 'x',
      );

      expect(groups.single.count, 1);
      expect(groups.single.skipped, 2);
    });

    test('الترتيب طبيعي: sticker2 قبل sticker10', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('sticker10.webp'),
          _file('sticker2.webp'),
        ],
        folderName: 'x',
      );

      expect(
        groups.single.stickers.map((s) => s.displayName).toList(),
        <String>['sticker2.webp', 'sticker10.webp'],
      );
    });

    test('الوصف بيوضّح المتحرك والمكرر والمتجاهل', () {
      final groups = groupSafFiles(
        <SafStickerFile>[
          _file('a.webp', hash: 'a', animated: true),
          _file('b.webp', hash: 'a'),
          _file('c.png'),
        ],
        folderName: 'x',
      );

      expect(groups.single.hasAnimated, isTrue);
      expect(groups.single.subtitle.contains('فيه متحرك'), isTrue);
      expect(groups.single.subtitle.contains('مكرر'), isTrue);
      expect(groups.single.subtitle.contains('اتجاهل'), isTrue);
    });
  });

  group('حدود الملصق المتحرك', () {
    test('المتحرك لحد ٥٠٠ كيلوبايت بيعدّي', () {
      final bytes = _animated(512, 512, size: 400 * 1024);
      final check = validateSticker(bytes: bytes, size: bytes.length);
      expect(check.passed, isTrue);
      expect(check.reason, isNull);
    });

    test('المتحرك ٥٠٠ كيلوبايت بالظبط بيترفض', () {
      expect(
        validateSticker(
          bytes: _animated(512, 512),
          size: stickerAnimatedMaxBytes,
        ).reason,
        StickerRejectReason.tooLarge,
      );
    });

    test('الثابت لسه بيترفض عند ١٠٠ كيلوبايت', () {
      expect(
        validateSticker(bytes: _still(512, 512), size: stickerMaxBytes).reason,
        StickerRejectReason.tooLarge,
      );
    });

    test('المتحرك لازم يكون ٥١٢×٥١٢ زي الثابت', () {
      expect(
        validateSticker(
          bytes: _animated(300, 300),
          size: 1000,
        ).reason,
        StickerRejectReason.tooBig,
      );
    });
  });

  group('حزمة .wastickers متحركة', () {
    Uint8List zipOf(Map<String, List<int>> entries) {
      final archive = Archive();
      entries.forEach((name, bytes) {
        archive.addFile(ArchiveFile.bytes(name, bytes));
      });
      return Uint8List.fromList(ZipEncoder().encode(archive));
    }

    test('حزمة contents.json فيها ملصق متحرك بتتقري', () {
      final bytes = zipOf(<String, List<int>>{
        'contents.json': utf8.encode(jsonEncode(<String, Object?>{
          'sticker_packs': <Map<String, Object?>>[
            <String, Object?>{
              'identifier': 'p1',
              'name': 'متحركة',
              'publisher': 'سارة',
              'animated_sticker_pack': true,
              'tray_image_file': 'tray.webp',
              'stickers': <Map<String, Object?>>[
                <String, Object?>{'image_file': 'a.webp', 'emojis': <String>['😀']},
              ],
            },
          ],
        })),
        'tray.webp': _still(96, 96),
        'a.webp': _animated(512, 512, size: 300 * 1024),
      });

      final pack = readWastickers(bytes);
      expect(pack.name, 'متحركة');
      expect(pack.stickers, hasLength(1));
      expect(pack.stickers.single.emojis, <String>['😀']);
    });

    test('ملصق متحرك أكبر من ٥٠٠ كيلوبايت بيرفض الحزمة', () {
      final bytes = zipOf(<String, List<int>>{
        'contents.json': utf8.encode(jsonEncode(<String, Object?>{
          'sticker_packs': <Map<String, Object?>>[
            <String, Object?>{
              'name': 'متحركة',
              'publisher': 'سارة',
              'animated_sticker_pack': true,
              'tray_image_file': 'tray.webp',
              'stickers': <Map<String, Object?>>[
                <String, Object?>{'image_file': 'big.webp'},
              ],
            },
          ],
        })),
        'tray.webp': _still(96, 96),
        'big.webp': _animated(512, 512, size: stickerAnimatedMaxBytes),
      });

      expect(
        () => readWastickers(bytes),
        throwsA(isA<WastickersException>()),
      );
    });
  });

  group('خدمة استيراد المجلد', () {
    test('بتبني الحزمة وترفعها بنفس مسار الحزم وبتسجّل الـhash', () async {
      final sink = _FakeSink();
      final ledger = _FakeLedger();
      final channel = _FakeChannel(<String, Uint8List>{
        'content://test/a.webp': _still(512, 512),
        'content://test/b.webp': _still(512, 512),
        'content://test/tray': _still(96, 96),
      });
      final service = StickerSafImportService(
        channel: channel,
        importer: WastickersImportService(
          sink: sink,
          converter: (_) async => _still(96, 96),
        ),
        ledger: ledger,
      );

      final group = groupSafFiles(
        <SafStickerFile>[
          _file('a.webp', packId: 'p1', packName: 'قطط', publisher: 'سارة'),
          _file('b.webp', packId: 'p1', packName: 'قطط', publisher: 'سارة'),
          _file('tray', packId: 'p1', width: 96, height: 96),
        ],
        folderName: 'WhatsApp Stickers',
      ).single;

      final outcome = await service.importGroup(
        uid: 'u1',
        group: group,
        progress: ValueNotifier<StickerImportProgress>(
          const StickerImportProgress(),
        ),
      );

      expect(outcome.error, isNull);
      expect(outcome.added, 2);
      expect(sink.packName, 'قطط');
      expect(sink.publisher, 'سارة');
      expect(sink.trayPath, isNotNull);
      expect(sink.rows, hasLength(2));
      expect(sink.attachedPackId, 'pack-1');
      expect(ledger.hashes, containsAll(<String>['hash-a.webp', 'hash-b.webp']));
    });

    test('الملصق المطابق بيترفع بنفس بايتاته — مفيش أي إعادة ترميز', () async {
      // قاعدة: الملف المطابق (٥١٢×٥١٢ WebP في الحد) بيتخزن زي ما هو.
      // أي إعادة ترميز بتمسح الـEXIF وتغيّر البايتات، وده بيكسر منع
      // التكرار بالـhash. التحويل للملفات اللي خارج المواصفة بس.
      final sink = _FakeSink();
      final original = _still(512, 512, size: 4096);
      var conversions = 0;
      final service = StickerSafImportService(
        channel: _FakeChannel(<String, Uint8List>{
          'content://test/a.webp': original,
          'content://test/tray': _still(96, 96),
        }),
        importer: WastickersImportService(
          sink: sink,
          converter: (_) async {
            conversions++;
            return _still(96, 96);
          },
        ),
        ledger: _FakeLedger(),
      );

      final outcome = await service.importGroup(
        uid: 'u1',
        group: groupSafFiles(
          <SafStickerFile>[
            _file('a.webp'),
            _file('tray', width: 96, height: 96),
          ],
          folderName: 'x',
        ).single,
      );

      expect(outcome.error, isNull);
      expect(conversions, 0, reason: 'مفيش تحويل: الملصق والأيقونة مطابقين');
      final uploaded = sink.uploadedBytes.last;
      expect(uploaded, equals(original), reason: 'الرفع بالبايتات الأصلية');
      expect(stickerContentHash(uploaded), stickerContentHash(original));
    });

    test('من غير أيقونة: أول ملصق بيتحول لأيقونة ٩٦×٩٦', () async {
      final sink = _FakeSink();
      var conversions = 0;
      final channel = _FakeChannel(<String, Uint8List>{
        'content://test/a.webp': _still(512, 512),
      });
      final service = StickerSafImportService(
        channel: channel,
        importer: WastickersImportService(
          sink: sink,
          converter: (_) async {
            conversions++;
            return _still(96, 96);
          },
        ),
        ledger: _FakeLedger(),
      );

      final group = groupSafFiles(
        <SafStickerFile>[_file('a.webp')],
        folderName: 'x',
      ).single;

      final outcome = await service.importGroup(uid: 'u1', group: group);

      expect(outcome.error, isNull);
      expect(outcome.added, 1);
      expect(conversions, 1, reason: 'تحويل واحد بس: الأيقونة');
    });

    test('ملصق مرفوض: رسالة فيها اسم الملف ومفيش أي كتابة', () async {
      final sink = _FakeSink();
      final channel = _FakeChannel(<String, Uint8List>{
        'content://test/big.webp': _still(300, 300),
      });
      final service = StickerSafImportService(
        channel: channel,
        importer: WastickersImportService(sink: sink),
        ledger: _FakeLedger(),
      );

      final outcome = await service.importGroup(
        uid: 'u1',
        group: groupSafFiles(
          <SafStickerFile>[_file('big.webp')],
          folderName: 'x',
        ).single,
      );

      expect(outcome.error, contains('big.webp'));
      expect(sink.calls, isEmpty);
    });

    test('الملف المستورد قبل كده مش بيرجع في الحزم تاني', () async {
      final ledger = _FakeLedger(<String>{'hash-a.webp'});
      final service = StickerSafImportService(
        channel: _FakeChannel(<String, Uint8List>{
          'content://test/a.webp': _still(512, 512),
          'content://test/b.webp': _still(512, 512),
        }),
        importer: WastickersImportService(sink: _FakeSink()),
        ledger: ledger,
      );

      final groups = await service.groups(
        SafFolderListing(
          treeUri: 'content://tree',
          folderName: 'WhatsApp Stickers',
          files: <SafStickerFile>[
            _file('a.webp', hash: 'hash-a.webp'),
            _file('b.webp', hash: 'hash-b.webp'),
          ],
        ),
      );

      expect(groups.single.count, 1);
      expect(groups.single.stickers.single.displayName, 'b.webp');
    });

    test('حزمة فيها ١٢١ ملصق بترفض قبل أي قراءة', () async {
      final channel = _FakeChannel(const <String, Uint8List>{});
      final service = StickerSafImportService(
        channel: channel,
        importer: WastickersImportService(sink: _FakeSink()),
        ledger: _FakeLedger(),
      );
      final stickers = <SafStickerFile>[
        for (var i = 0; i < 121; i++) _file('s$i.webp', hash: 'h$i'),
      ];
      final group = groupSafFiles(stickers, folderName: 'x').single;

      final outcome = await service.importGroup(uid: 'u1', group: group);

      expect(outcome.error, contains('١٢٠'));
      expect(outcome.added, 0);
    });
  });

  group('سجل الـhash', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    test('بيحفظ ويرجّع البصمات', () async {
      final ledger = PrefsStickerHashLedger();
      expect(await ledger.knownHashes(), isEmpty);

      await ledger.remember(<String>['a', 'b']);
      await ledger.remember(<String>['b', 'c']);

      expect(await ledger.knownHashes(), <String>{'a', 'b', 'c'});
    });

    test('بيحتفظ بآخر ٥٠٠٠ بصمة بس', () async {
      final ledger = PrefsStickerHashLedger();
      await ledger.remember(<String>[
        for (var i = 0; i < PrefsStickerHashLedger.maxEntries + 10; i++) 'h$i',
      ]);

      final known = await ledger.knownHashes();
      expect(known.length, PrefsStickerHashLedger.maxEntries);
      expect(known.contains('h0'), isFalse);
      expect(known.contains('h${PrefsStickerHashLedger.maxEntries + 9}'), isTrue);
    });
  });
}
