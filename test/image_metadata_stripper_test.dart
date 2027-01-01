import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/image_compressor.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/image_metadata_stripper.dart';

/// الصور اللي بنختبر عليها في `test/assets/exif/` — صور حقيقية صغيرة
/// (٤٠٠×٣٠٠) فيها EXIF فعلي: GPS، Make، Model، وقت، واتجاه.
Uint8List _fixture(String name) =>
    File('test/assets/exif/$name').readAsBytesSync();

/// بيفكّ الصورة فعليًا — أهم من أي فحص بايتات: الناتج لازم يتقرا.
Future<({int width, int height})> _decode(Uint8List bytes) async {
  final ui.Codec codec = await ui.instantiateImageCodec(bytes);
  final ui.FrameInfo frame = await codec.getNextFrame();
  final ({int width, int height}) size =
      (width: frame.image.width, height: frame.image.height);
  frame.image.dispose();
  codec.dispose();
  return size;
}

/// هل النص موجود حرفيًا في البايتات؟
bool _hasText(Uint8List bytes, String text) {
  final List<int> needle = ascii.encode(text);
  for (var i = 0; i + needle.length <= bytes.length; i++) {
    var hit = true;
    for (var j = 0; j < needle.length; j++) {
      if (bytes[i + j] != needle[j]) {
        hit = false;
        break;
      }
    }
    if (hit) return true;
  }
  return false;
}

/// علامات JPEG بالترتيب (اسم مختصر) — لمعرفة إيه اللي فضل بعد التجريد.
List<String> _jpegMarkers(Uint8List b) {
  final List<String> out = <String>[];
  var offset = 2;
  while (offset + 1 < b.length) {
    if (b[offset] != 0xFF) break;
    final int marker = b[offset + 1];
    if (marker == 0xDA) {
      out.add('SOS');
      break;
    }
    if (marker == 0xD9) {
      out.add('EOI');
      break;
    }
    final int length = (b[offset + 2] << 8) | b[offset + 3];
    final String name = marker >= 0xE0 && marker <= 0xEF
        ? 'APP${marker - 0xE0}'
        : (marker == 0xFE ? 'COM' : marker.toString());
    out.add(name);
    offset += 2 + length;
  }
  return out;
}

/// حاويات PNG بالترتيب.
List<String> _pngChunks(Uint8List b) {
  final List<String> out = <String>[];
  var offset = 8;
  while (offset + 12 <= b.length) {
    final int length = (b[offset] << 24) |
        (b[offset + 1] << 16) |
        (b[offset + 2] << 8) |
        b[offset + 3];
    out.add(String.fromCharCodes(b, offset + 4, offset + 8));
    offset += 12 + length;
  }
  return out;
}

/// حاويات WebP + حجم RIFF المعلن + بتّات VP8X.
({int riff, List<String> chunks, int? flags}) _webpInfo(Uint8List b) {
  final int riff = b[4] | (b[5] << 8) | (b[6] << 16) | (b[7] << 24);
  final List<String> chunks = <String>[];
  int? flags;
  var offset = 12;
  while (offset + 8 <= b.length) {
    final String fourcc = String.fromCharCodes(b, offset, offset + 4);
    final int size = b[offset + 4] |
        (b[offset + 5] << 8) |
        (b[offset + 6] << 16) |
        (b[offset + 7] << 24);
    if (fourcc == 'VP8X') flags = b[offset + 8];
    chunks.add(fourcc);
    offset += 8 + size + (size.isOdd ? 1 : 0);
  }
  return (riff: riff, chunks: chunks, flags: flags);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('JPEG', () {
    test('صورة أصغر من حد الضغط: GPS وMake وModel مش في الناتج', () {
      final Uint8List original = _fixture('photo_rotated.jpg');
      expect(original.length, lessThan(ImageCompressor.smallFloor));
      expect(_hasText(original, 'Pixel 9 Pro'), isTrue,
          reason: 'الملف الأصلي لازم يكون فيه ميتاداتا قبل الاختبار');

      final Uint8List? clean = ImageMetadataStripper.strip(original);
      expect(clean, isNotNull);
      expect(_hasText(clean!, 'Pixel 9 Pro'), isFalse);
      expect(_hasText(clean, 'GPS'), isFalse);
      expect(clean.length, lessThan(original.length));
    });

    test('الاتجاه 6 بيفضل موجود بعد التجريد (الصورة مش بتنام على جنبها)', () {
      final Uint8List original = _fixture('photo_rotated.jpg');
      expect(ImageMetadataStripper.jpegOrientation(original), 6);

      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      expect(ImageMetadataStripper.jpegOrientation(clean), 6);

      // APP1 واحد بس، وهو اللي فيه وسم الاتجاه — مفيش GPS ولا Make/Model.
      expect(_jpegMarkers(clean).where((String m) => m == 'APP1').length, 1);
      expect(_hasText(clean, 'Pixel 9 Pro'), isFalse);
    });

    test('الاتجاه 1: APP1 بيتشال بالكامل ومفيش اتجاه متبقي', () {
      final Uint8List original = _fixture('photo_plain.jpg');
      expect(ImageMetadataStripper.jpegOrientation(original), 1);

      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      expect(ImageMetadataStripper.jpegOrientation(clean), isNull);
      expect(_jpegMarkers(clean), isNot(contains('APP1')));
      expect(_hasText(clean, 'Pixel 9 Pro'), isFalse);
    });

    test('الصورة لسه بتتفك صح بعد التجريد وبنفس المقاس', () async {
      final Uint8List original = _fixture('photo_rotated.jpg');
      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      final ({int width, int height}) before = await _decode(original);
      final ({int width, int height}) after = await _decode(clean);
      expect(after, before);
      // الصورة الخام ٤٠٠×٣٠٠ واتجاهها 6: المفك بيطبّق الاتجاه فبيطلّعها
      // ٣٠٠×٤٠٠ معتدلة. لو التجريد كان شال وسم الاتجاه، الرقمين دول
      // كانوا رجعوا ٤٠٠×٣٠٠.
      expect(after.width, 300);
      expect(after.height, 400);
    });

    test('SOF/DHT/DQT/SOS/EOI زي ما هي', () {
      final Uint8List clean =
          ImageMetadataStripper.strip(_fixture('photo_rotated.jpg'))!;
      final List<String> markers = _jpegMarkers(clean);
      expect(markers, contains('192')); // SOF0
      expect(markers, contains('196')); // DHT
      expect(markers, contains('219')); // DQT
      expect(markers, contains('SOS'));
      expect(clean.sublist(clean.length - 2), <int>[0xFF, 0xD9]); // EOI
      // APP0 (JFIF) مش ميتاداتا: بيتسيب.
      expect(markers.first, 'APP0');
    });

    test('صورة من غير ميتاداتا: مفيش تغيير (null)', () {
      expect(ImageMetadataStripper.strip(_fixture('photo_clean.jpg')), isNull);
    });
  });

  group('PNG', () {
    test('eXIf/tEXt/zTXt/iTXt/tIME بيتشالوا', () {
      final Uint8List original = _fixture('photo_text.png');
      expect(_pngChunks(original), contains('eXIf'));
      expect(_pngChunks(original), contains('tEXt'));

      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      final List<String> chunks = _pngChunks(clean);
      for (final String gone in <String>[
        'eXIf',
        'tEXt',
        'zTXt',
        'iTXt',
        'tIME',
      ]) {
        expect(chunks, isNot(contains(gone)));
      }
      // الحاويات اللي بيفكّ بيها لازم تفضل.
      expect(chunks, contains('IHDR'));
      expect(chunks, contains('IDAT'));
      expect(chunks, contains('IEND'));
      expect(_hasText(clean, 'Abdullah'), isFalse);
    });

    test('الصورة لسه بتتفك صح بعد التجريد', () async {
      final Uint8List original = _fixture('photo_text.png');
      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      final ({int width, int height}) size = await _decode(clean);
      expect(size.width, 400);
      expect(size.height, 300);
    });

    test('PNG من غير ميتاداتا: مفيش تغيير (null)', () {
      expect(ImageMetadataStripper.strip(_fixture('photo_clean.png')), isNull);
    });
  });

  group('WebP', () {
    test('EXIF وXMP بيتشالوا وحجم RIFF وVP8X بيتظبطوا', () {
      final Uint8List original = _fixture('photo_exif.webp');
      final ({int riff, List<String> chunks, int? flags}) before =
          _webpInfo(original);
      expect(before.chunks, contains('EXIF'));
      expect(before.chunks, contains('XMP '));
      expect(before.flags, isNotNull);
      // بتّات EXIF (0x08) وXMP (0x04) مرفوعة قبل التجريد.
      expect(before.flags! & 0x08, 0x08);
      expect(before.flags! & 0x04, 0x04);

      final Uint8List clean = ImageMetadataStripper.strip(original)!;
      final ({int riff, List<String> chunks, int? flags}) after =
          _webpInfo(clean);
      expect(after.chunks, isNot(contains('EXIF')));
      expect(after.chunks, isNot(contains('XMP ')));
      expect(after.chunks, contains('VP8X'));
      expect(after.chunks, contains('VP8 '));
      // البتّات اتصفّرت.
      expect(after.flags! & 0x08, 0);
      expect(after.flags! & 0x04, 0);
      // حجم RIFF بيغطي الملف كله بعد ما قصر.
      expect(after.riff, clean.length - 8);
      expect(clean.length, lessThan(original.length));
    });

    test('الـWebP لسه بيتقرا بعد التجريد', () async {
      final Uint8List clean =
          ImageMetadataStripper.strip(_fixture('photo_exif.webp'))!;
      final ({int width, int height}) size = await _decode(clean);
      expect(size.width, 400);
      expect(size.height, 300);
    });
  });

  group('ImageCompressor.stripMetadata', () {
    test('ملف صغير: بيرجع نسخة منزوعة الميتاداتا من غير ما يلمس الأصل',
        () async {
      final Directory dir = Directory.systemTemp.createTempSync('exif_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File original = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(_fixture('photo_rotated.jpg'));

      final CompressedImage? out = await ImageCompressor.stripMetadata(
        file: original,
        name: 'صورة.jpg',
        mime: 'image/jpeg',
        size: original.lengthSync(),
      );
      expect(out, isNotNull);
      expect(out!.mime, 'image/jpeg');
      expect(out.name, 'صورة.jpg');
      expect(out.size, lessThan(out.originalSize));
      final Uint8List bytes = out.file!.readAsBytesSync();
      expect(_hasText(bytes, 'Pixel 9 Pro'), isFalse);
      expect(ImageMetadataStripper.jpegOrientation(bytes), 6);
      // الأصل زي ما هو — مش من حقنا نعدّل ملف المستخدم.
      expect(
        _hasText(original.readAsBytesSync(), 'Pixel 9 Pro'),
        isTrue,
      );
    });

    test('نوع مش مدعوم (GIF): مفيش لمس', () async {
      final Directory dir = Directory.systemTemp.createTempSync('exif_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File file = File('${dir.path}/anim.gif')
        ..writeAsBytesSync(_fixture('photo_clean.png'));

      expect(
        await ImageCompressor.stripMetadata(
          file: file,
          name: 'anim.gif',
          mime: 'image/gif',
          size: file.lengthSync(),
        ),
        isNull,
      );
    });
  });

  group('ImageCompressor.compressFile — مسار التخطي', () {
    test('صورة تحت حد الضغط بترجع منزوعة الميتاداتا مش null', () async {
      final Directory dir = Directory.systemTemp.createTempSync('exif_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      final File original = File('${dir.path}/small.jpg')
        ..writeAsBytesSync(_fixture('photo_rotated.jpg'));

      final CompressedImage? out = await ImageCompressor.compressFile(
        file: original,
        name: 'small.jpg',
        mime: 'image/jpeg',
        size: original.lengthSync(),
      );
      expect(out, isNotNull);
      expect(out!.mime, 'image/jpeg');
      expect(_hasText(out.file!.readAsBytesSync(), 'Pixel 9 Pro'), isFalse);
    });
  });

  group('MediaService.upload — الباب الأخير قبل الرفع', () {
    late Directory dir;
    late File photo;
    late String capturedMime;
    late Uint8List capturedBytes;
    late String capturedPath;
    late String capturedName;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('upload_strip_test');
      photo = File('${dir.path}/photo.jpg')
        ..writeAsBytesSync(_fixture('photo_rotated.jpg'));
      capturedPath = '';
      capturedName = '';
      MediaService.debugUpload = ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        capturedMime = media.mime;
        capturedName = media.name;
        capturedPath = media.localFile?.path ?? '';
        capturedBytes = media.bytes ?? media.localFile!.readAsBytesSync();
        return '$chatId/$uid/photo.jpg';
      };
    });

    tearDown(() {
      MediaService.debugUpload = null;
      dir.deleteSync(recursive: true);
    });

    test('مفتاح «الجودة الأصلية»: الصورة الخام بتتجرّد قبل ما تطلع', () async {
      final String path = await MediaService.instance.upload(
        chatId: 'c1',
        uid: 'u1',
        media: PickedMedia(
          file: photo,
          name: 'photo.jpg',
          mime: 'image/jpeg',
          size: photo.lengthSync(),
          isImage: true,
        ),
      );
      expect(path, 'c1/u1/photo.jpg');
      expect(capturedMime, 'image/jpeg');
      expect(_hasText(capturedBytes, 'Pixel 9 Pro'), isFalse);
      expect(_hasText(capturedBytes, 'GPS'), isFalse);
      expect(ImageMetadataStripper.jpegOrientation(capturedBytes), 6);
      // النسخة المؤقتة اتمسحت بعد الرفع، والأصل مكانه.
      expect(File(capturedPath).existsSync(), isFalse);
      expect(photo.existsSync(), isTrue);
    });

    test('صورة بتتبعت كمستند: نفس الحماية', () async {
      await MediaService.instance.upload(
        chatId: 'c1',
        uid: 'u1',
        media: PickedMedia(
          file: photo,
          name: 'تقرير.jpg',
          mime: 'image/jpeg',
          size: photo.lengthSync(),
          isImage: true,
        ),
      );
      expect(capturedName, 'تقرير.jpg');
      expect(_hasText(capturedBytes, 'Pixel 9 Pro'), isFalse);
      expect(_hasText(capturedBytes, 'GPS'), isFalse);
    });

    test('PDF والفيديو مش صور: بيعدّوا زي ما هم', () async {
      final File pdf = File('${dir.path}/doc.pdf')
        ..writeAsBytesSync(List<int>.filled(64, 7));
      await MediaService.instance.upload(
        chatId: 'c1',
        uid: 'u1',
        media: PickedMedia(
          file: pdf,
          name: 'doc.pdf',
          mime: 'application/pdf',
          size: pdf.lengthSync(),
        ),
      );
      expect(capturedMime, 'application/pdf');
      expect(capturedPath, pdf.path);
      expect(File(capturedPath).readAsBytesSync(), pdf.readAsBytesSync());
    });
  });
}
