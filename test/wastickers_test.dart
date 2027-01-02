import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/wastickers.dart';

/// هيدر WebP مضغوط بفقد (VP8) — نفس الشكل اللي `sticker_import_test.dart`
/// بيستخدمه، عشان الملف هنا يبقى ملصق حقيقي بالنسبة للتحقق مش بايتات
/// عشوائية.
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

Uint8List _png({int size = 64}) {
  final bytes = Uint8List(size < 16 ? 16 : size);
  bytes.setRange(0, 8, <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  return bytes;
}

/// PNG بعرض/طول حقيقيين في IHDR (لاختبار تمييز الأيقونة بالمقاس).
Uint8List _pngSized(int width, int height) {
  final bytes = Uint8List(48);
  bytes.setRange(0, 8, <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  bytes.setRange(12, 16, 'IHDR'.codeUnits);
  bytes[16] = (width >> 24) & 0xFF;
  bytes[17] = (width >> 16) & 0xFF;
  bytes[18] = (width >> 8) & 0xFF;
  bytes[19] = width & 0xFF;
  bytes[20] = (height >> 24) & 0xFF;
  bytes[21] = (height >> 16) & 0xFF;
  bytes[22] = (height >> 8) & 0xFF;
  bytes[23] = height & 0xFF;
  return bytes;
}

Uint8List _jpeg({int size = 64}) {
  final bytes = Uint8List(size < 16 ? 16 : size);
  bytes.setRange(0, 3, <int>[0xFF, 0xD8, 0xFF]);
  return bytes;
}

/// بيبني `.wastickers` من خريطة اسم → بايتات.
Uint8List _zip(Map<String, List<int>> entries) {
  final archive = Archive();
  entries.forEach((name, bytes) {
    archive.addFile(ArchiveFile.bytes(name, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

String _officialManifest({
  String name = 'حزمة القطط',
  String publisher = 'أحمد',
  String tray = 'tray.webp',
  List<Map<String, Object?>>? stickers,
  bool animated = false,
}) =>
    jsonEncode(<String, Object?>{
      'android_play_store_link': '',
      'ios_app_store_link': '',
      'sticker_packs': <Map<String, Object?>>[
        <String, Object?>{
          'identifier': 'cats',
          'name': name,
          'publisher': publisher,
          'tray_image_file': tray,
          'image_data_version': '1',
          'animated_sticker_pack': animated,
          'stickers': stickers ??
              <Map<String, Object?>>[
                <String, Object?>{
                  'image_file': 'zebra.webp',
                  'emojis': <String>['🦓'],
                },
                <String, Object?>{
                  'image_file': 'apple.webp',
                  'emojis': <String>['🍎', '🍏'],
                },
                <String, Object?>{
                  'image_file': 'moon.webp',
                  'emojis': <String>[]
                },
              ],
        },
      ],
    });

void main() {
  group('قراءة حزمة واتساب', () {
    test('حزمة سليمة: الاسم والمؤلف والأيقونة والعدد والترتيب', () {
      final bytes = _zip(<String, List<int>>{
        'sticker_packs.json': utf8.encode(_officialManifest()),
        'tray.webp': _webp(96, 96),
        'zebra.webp': _webp(512, 512),
        'apple.webp': _webp(512, 512),
        'moon.webp': _webp(512, 512),
      });

      final pack = readWastickers(bytes);

      expect(pack.name, 'حزمة القطط');
      expect(pack.publisher, 'أحمد');
      expect(pack.trayName, 'tray.webp');
      expect(pack.stickers.length, 3);
      // الترتيب ترتيب المانيفست، مش أبجدي.
      expect(
        pack.stickers.map((s) => s.sourceName),
        <String>['zebra.webp', 'apple.webp', 'moon.webp'],
      );
      expect(pack.stickers[1].emojis, <String>['🍎', '🍏']);
      expect(pack.stickers.every((s) => !s.needsConversion), isTrue);
    });

    test('مانيفست مسطّح (manifest.json) بيتقرا برضه', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'Pack',
          'author': 'Someone',
          'tray': 'tray.webp',
          'stickers': <Object?>['a.webp', 'b.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
        'b.webp': _webp(512, 512),
      });

      final pack = readWastickers(bytes);
      expect(pack.name, 'Pack');
      expect(pack.publisher, 'Someone');
      expect(pack.stickers.length, 2);
      expect(pack.stickers.first.emojis, isEmpty);
    });

    test('أيقونة اسمها icon.png بتتعرف بالمقاس مش بالاسم', () {
      final bytes = _zip(<String, List<int>>{
        'title.txt': utf8.encode('حزمة بأيقونة صغيرة'),
        'author.txt': utf8.encode('منى'),
        'icon.png': _pngSized(96, 96),
        'a.webp': _webp(512, 512),
        'b.webp': _webp(512, 512),
      });

      final pack = readWastickers(bytes);
      expect(pack.trayName, 'icon.png');
      expect(pack.stickers, hasLength(2));
    });

    test('title.txt فيه BOM: الاسم من غير حرف خفي', () {
      final bytes = _zip(<String, List<int>>{
        'title.txt': <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('حزمة نظيفة')],
        'author.txt': utf8.encode('منى'),
        'tray.png': _png(),
        'a.webp': _webp(512, 512),
      });

      expect(readWastickers(bytes).name, 'حزمة نظيفة');
    });

    test('الحزم اللي فيها title.txt/author.txt بتتقرا', () {
      final bytes = _zip(<String, List<int>>{
        'title.txt': utf8.encode('حزمة نصية'),
        'author.txt': utf8.encode('منى'),
        'tray.png': _png(),
        '02.webp': _webp(512, 512),
        '01.webp': _webp(512, 512),
        '10.webp': _webp(512, 512),
      });

      final pack = readWastickers(bytes);
      expect(pack.name, 'حزمة نصية');
      expect(pack.publisher, 'منى');
      expect(pack.trayNeedsConversion, isTrue);
      // ترتيب طبيعي: ١ قبل ٢ قبل ١٠.
      expect(
        pack.stickers.map((s) => s.sourceName),
        <String>['01.webp', '02.webp', '10.webp'],
      );
    });

    test('PNG/JPG بيتعلّموا للتحويل مش بيرفضوا', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.png',
          'stickers': <Object?>['one.png', 'two.jpg'],
        })),
        'tray.png': _png(),
        'one.png': _png(),
        'two.jpg': _jpeg(),
      });

      final pack = readWastickers(bytes);
      expect(pack.trayNeedsConversion, isTrue);
      expect(pack.stickers.every((s) => s.needsConversion), isTrue);
    });
  });

  group('رفض الحزم الغلط', () {
    void expectProblem(
      Uint8List bytes,
      WastickersProblem problem, {
      String? detailContains,
    }) {
      try {
        readWastickers(bytes);
        fail('المفروض الحزمة تترفض بـ${problem.name}');
      } on WastickersException catch (error) {
        expect(error.problem, problem);
        if (detailContains != null) {
          expect(error.detail ?? '', contains(detailContains));
        }
        expect(error.message, isNotEmpty);
      }
    }

    test('ملصق ١٠٠ كيلوبايت بالظبط بيتـرفض برسالة واضحة', () {
      final big = _webp(512, 512, size: stickerMaxBytes);
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['big.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'big.webp': big,
      });

      expectProblem(
        bytes,
        WastickersProblem.stickerInvalid,
        detailContains: 'big.webp',
      );
      try {
        readWastickers(bytes);
      } on WastickersException catch (error) {
        // الرسالة بتقول الحد بالظبط، مش «حصل خطأ».
        expect(error.detail, contains(StickerRejectReason.tooLarge.arabic));
      }
    });

    test('ملصق مش صورة بيترفض', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['fake.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'fake.webp': utf8.encode('not an image'),
      });
      expectProblem(bytes, WastickersProblem.stickerInvalid);
    });

    test('مانيفست مكسور (JSON غلط) بيترفض قبل أي حاجة', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode('{ this is not json'),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      });
      expectProblem(bytes, WastickersProblem.badManifest);
    });

    test('مانيفست ناقص اسم أو مؤلف بيترفض', () {
      final noName = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': '   ',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['a.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      });
      expectProblem(noName, WastickersProblem.emptyName);

      final noAuthor = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'tray': 'tray.webp',
          'stickers': <Object?>['a.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      });
      expectProblem(noAuthor, WastickersProblem.emptyAuthor);
    });

    test('أيقونة ناقصة أو غير معلنة بيترفض', () {
      final missingTrayFile = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['a.webp'],
        })),
        'a.webp': _webp(512, 512),
      });
      expectProblem(
        missingTrayFile,
        WastickersProblem.noTray,
        detailContains: 'tray.webp',
      );

      final noTrayKey = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'stickers': <Object?>['a.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      });
      expectProblem(noTrayKey, WastickersProblem.noTray);
    });

    test('ملصق مذكور في المانيفست ومش موجود في الملف', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['ghost.webp'],
        })),
        'tray.webp': _webp(96, 96),
      });
      expectProblem(
        bytes,
        WastickersProblem.stickerInvalid,
        detailContains: 'ghost.webp',
      );
    });

    test('حزمة فاضية من الملصقات', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>[],
        })),
        'tray.webp': _webp(96, 96),
      });
      expectProblem(bytes, WastickersProblem.noStickers);
    });

    test('حزمة متحركة مقبولة: الحد بيتطبق على كل ملصق لوحده', () {
      // قبل كده كانت كل حزمة متحركة بتترفض قبل حتى ما تتقرا ملصقاتها،
      // وده كان بيرمي أغلب حزم السوق. الحد الصح: ٥٠٠ كيلوبايت للمتحرك.
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(_officialManifest(animated: true)),
        'tray.webp': _webp(96, 96),
        'zebra.webp': _webp(512, 512),
        'apple.webp': _webp(512, 512),
        'moon.webp': _webp(512, 512),
      });
      final pack = readWastickers(bytes);
      expect(pack.stickers, hasLength(3));
    });

    test('ملف مش zip خالص', () {
      expectProblem(
        Uint8List.fromList(utf8.encode('hello world, not a zip')),
        WastickersProblem.notZip,
      );
    });

    test('مسار غير آمن (خروج من المجلد) بيترفض', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['../evil.webp'],
        })),
        'tray.webp': _webp(96, 96),
        '../evil.webp': _webp(512, 512),
      });
      expectProblem(bytes, WastickersProblem.unsafePath);
    });

    test('عدد ملفات أكتر من الحد', () {
      final entries = <String, List<int>>{
        'manifest.json': utf8.encode(jsonEncode(<String, Object?>{
          'name': 'P',
          'author': 'A',
          'tray': 'tray.webp',
          'stickers': <Object?>['a.webp'],
        })),
        'tray.webp': _webp(96, 96),
        'a.webp': _webp(512, 512),
      };
      for (var i = 0; i < wastickersMaxEntries; i++) {
        entries['filler_$i.bin'] = <int>[i & 0xFF];
      }
      expectProblem(_zip(entries), WastickersProblem.tooManyEntries);
    });

    test('zip64 بيترفض قبل الفك', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode('{}'),
        'a.webp': _webp(512, 512),
      });
      // نعلّم سجل نهاية الـcentral directory كأنه zip64: العدّاد = 0xFFFF.
      for (var i = bytes.length - 22; i >= 0; i--) {
        if (bytes[i] == 0x50 &&
            bytes[i + 1] == 0x4B &&
            bytes[i + 2] == 0x05 &&
            bytes[i + 3] == 0x06) {
          bytes[i + 10] = 0xFF;
          bytes[i + 11] = 0xFF;
          break;
        }
      }
      expect(looksLikeZip64(bytes), isTrue);
      expectProblem(bytes, WastickersProblem.zip64);
    });

    test('حزمة مشفّرة بتترفض برسالة التشفير', () {
      final bytes = _zip(<String, List<int>>{
        'manifest.json': utf8.encode('{}'),
        'a.webp': _webp(512, 512),
      });
      // علامة التشفير هي البت ٠ في حقل general purpose flags، في الهيدر
      // المحلي (offset 6) وفي سجل الـcentral directory (offset 8).
      for (var i = 0; i + 4 < bytes.length; i++) {
        if (bytes[i] == 0x50 && bytes[i + 1] == 0x4B) {
          if (bytes[i + 2] == 0x03 && bytes[i + 3] == 0x04) {
            bytes[i + 6] = bytes[i + 6] | 0x01;
          } else if (bytes[i + 2] == 0x01 && bytes[i + 3] == 0x02) {
            bytes[i + 8] = bytes[i + 8] | 0x01;
          }
        }
      }
      expectProblem(bytes, WastickersProblem.encrypted);
    });
  });

  group('أدوات مساعدة', () {
    test('بصمة الصورة من البايتات مش من الامتداد', () {
      expect(sniffImageKind(_webp(10, 10)), ImageKind.webp);
      expect(sniffImageKind(_png()), ImageKind.png);
      expect(sniffImageKind(_jpeg()), ImageKind.jpeg);
      expect(sniffImageKind(Uint8List.fromList(<int>[1, 2, 3])),
          ImageKind.unknown);
    });

    test('أسماء المسارات الآمنة', () {
      expect(isSafeEntryName('tray.webp'), isTrue);
      expect(isSafeEntryName('stickers/01.webp'), isTrue);
      expect(isSafeEntryName('../evil.webp'), isFalse);
      expect(isSafeEntryName('/etc/passwd'), isFalse);
      expect(isSafeEntryName('a\\b.webp'), isFalse);
      expect(isSafeEntryName('c:evil.webp'), isFalse);
    });
  });
}
