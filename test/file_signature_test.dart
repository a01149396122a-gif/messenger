import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/file_signature.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/video_media.dart';

Uint8List bytes(List<int> head, {String tail = ''}) => Uint8List.fromList(
      <int>[...head, ...tail.codeUnits],
    );

void main() {
  group('نوع الملف من أول بايتاته', () {
    test('PDF', () {
      expect(
        mimeFromSignature(bytes('%PDF-1.7\n'.codeUnits)),
        'application/pdf',
      );
    });

    test('JPEG / PNG / WebP', () {
      expect(
        mimeFromSignature(bytes(<int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00])),
        'image/jpeg',
      );
      expect(
        mimeFromSignature(
          bytes(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00]),
        ),
        'image/png',
      );
      expect(
        mimeFromSignature(
          bytes(<int>[...'RIFF'.codeUnits, 0x24, 0x00, 0x00, 0x00, ...'WEBP'.codeUnits]),
        ),
        'image/webp',
      );
    });

    test('مش مسموح: GIF بيتعرف عشان الرفض يبقى مفهوم', () {
      expect(
        mimeFromSignature(bytes('GIF89a'.codeUnits)),
        'image/gif',
      );
      expect(extensionForMime.containsKey('image/gif'), isFalse);
    });

    test('docx وxlsx الاتنين zip والفرق في محتواهم', () {
      const zip = <int>[0x50, 0x4B, 0x03, 0x04];
      expect(
        mimeFromSignature(bytes(zip, tail: 'word/document.xml')),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
      expect(
        mimeFromSignature(bytes(zip, tail: 'xl/workbook.xml')),
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      );
      // zip عادي مش مستند أوفيس: مفيش نوع مسموح
      expect(mimeFromSignature(bytes(zip, tail: 'photos/a.jpg')), isNull);
    });

    test('zip اللي فهرسه في آخر الملف بيتقرا من الذيل', () {
      const zip = <int>[0x50, 0x4B, 0x03, 0x04];
      expect(
        mimeFromSignature(
          bytes(zip),
          tail: Uint8List.fromList('word/document.xml'.codeUnits),
        ),
        'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      );
    });

    test('Word القديم (OLE)', () {
      expect(
        mimeFromSignature(
          bytes(<int>[0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1, 0x00]),
        ),
        'application/msword',
      );
    });

    test('فيديو: mp4 وmov وm4a صوت', () {
      Uint8List ftyp(String brand) => Uint8List.fromList(
            <int>[0x00, 0x00, 0x00, 0x20, ...'ftyp'.codeUnits, ...brand.codeUnits],
          );
      expect(mimeFromSignature(ftyp('isom')), 'video/mp4');
      expect(mimeFromSignature(ftyp('mp42')), 'video/mp4');
      expect(mimeFromSignature(ftyp('qt  ')), 'video/quicktime');
      expect(mimeFromSignature(ftyp('M4A ')), 'audio/mp4');
    });

    test('صوت: mp3 وaac وogg', () {
      expect(mimeFromSignature(bytes('ID3'.codeUnits)), 'audio/mpeg');
      expect(mimeFromSignature(bytes(<int>[0xFF, 0xFB, 0x90, 0x00])), 'audio/mpeg');
      expect(mimeFromSignature(bytes(<int>[0xFF, 0xF1, 0x50, 0x80])), 'audio/aac');
      expect(mimeFromSignature(bytes('OggS'.codeUnits)), 'audio/ogg');
    });

    test('بايتات مش معروفة = null (يعني الملف يترفض)', () {
      expect(mimeFromSignature(bytes(<int>[1, 2, 3, 4, 5, 6])), isNull);
      expect(mimeFromSignature(Uint8List(0)), isNull);
    });
  });

  group('webm مسموح', () {
    test('في قايمة المنتقي وفي نوع الفيديو', () {
      expect(MediaService.allowedExtensions, contains('webm'));
      expect(VideoMedia.extensions, contains('webm'));
      expect(VideoMedia.mimeFor('clip.webm'), 'video/webm');
      expect(VideoMedia.isVideoMime('video/webm'), isTrue);
    });

    test('نفس امتداد الرفع اللي الباكت بيعرفه', () {
      expect(extensionForMime['video/webm'], 'webm');
    });
  });

  test('كل نوع مسموح له امتداد معروف (الاسم هيتصلح لو الامتداد ناقص)', () {
    for (final mime in <String>[
      'application/pdf',
      'text/plain',
      'application/msword',
      'video/mp4',
      'video/webm',
      'audio/mpeg',
    ]) {
      expect(extensionForMime[mime], isNotNull, reason: mime);
    }
  });
}
