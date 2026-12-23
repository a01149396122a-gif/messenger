import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_media.dart';

/// #64 بيوقّع هيدرز الـPUT كلها، فلازم النوع اللي بيتبعت في الهيدر يكون
/// حرفيًا نفس اللي السيرفر وقّع بيه — منضّف ومتوحّد.
void main() {
  group('normalizeMime', () {
    test('بياخد الجزء اللي قبل ; ويشيل المسافات', () {
      expect(normalizeMime('audio/mp4; codecs=mp4a.40.2'), 'audio/mp4');
      expect(normalizeMime('video/mp4;codecs=avc1'), 'video/mp4');
    });

    test('image/jpg بيبقى image/jpeg', () {
      expect(normalizeMime('image/jpg'), 'image/jpeg');
      expect(normalizeMime('IMAGE/JPG; q=1'), 'image/jpeg');
    });

    test('حروف كبيرة ومسافات حوالين', () {
      expect(normalizeMime('  IMAGE/JPEG  '), 'image/jpeg');
    });

    test('نوع عادي ما يتغيّرش', () {
      expect(normalizeMime('image/png'), 'image/png');
    });
  });

  group('رفض الأنواع اللي #64 مش عارفها', () {
    test('الخمسة بترجع رسالة رفض', () {
      for (final String mime in <String>[
        'video/x-matroska',
        'video/3gpp',
        'video/x-msvideo',
        'image/gif',
        'image/heic',
      ]) {
        expect(statusTypeRejection(mime), isNotNull, reason: mime);
      }
    });

    test('GIF له رسالة مختلفة', () {
      expect(statusTypeRejection('image/gif'), contains('GIF'));
      expect(statusTypeRejection('image/heic'), isNot(contains('GIF')));
    });

    test('الأنواع المسموحة بتعدي', () {
      expect(statusTypeRejection('image/jpeg'), isNull);
      expect(statusTypeRejection('image/webp'), isNull);
      expect(statusTypeRejection('video/mp4'), isNull);
    });

    test('الرفض بيحصل قبل أي نداء للسيرفر', () async {
      final StatusMedia media = StatusMedia();
      await expectLater(
        media.upload(
          uid: 'u1',
          media: StatusMediaBytes(
            bytes: Uint8List.fromList(<int>[1, 2, 3]),
            name: 'x.gif',
            mime: 'image/gif',
          ),
        ),
        throwsA(isA<StatusMediaUnsupported>()),
      );
    });
  });

  group('طول مسار الحالة', () {
    test('المسار تحت ٣٠٠ حرف والـstem محدود', () {
      final String path = StatusMedia.pathFor(
        uid: 'u' * 36,
        name: 'تقرير الإجازة الطويل جدا جدا جدا جدا.pdf',
      );
      expect(path.length, lessThan(300));
      final String key = path.split('/').last;
      final String stem = key.contains('.')
          ? key.substring(0, key.lastIndexOf('.'))
          : key;
      expect(stem.length, lessThanOrEqualTo(StatusMedia.maxKeyStem));
      expect(key.codeUnits.every((int c) => c < 128), isTrue);
      expect(key.endsWith('.pdf'), isTrue);
    });
  });
}
