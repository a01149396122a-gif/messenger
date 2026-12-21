import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/image_compressor.dart';

void main() {
  group('ImageCompressor.worthCompressing', () {
    test('الصورة الصغيرة مش بتتضغط', () {
      expect(ImageCompressor.worthCompressing(40 * 1024, mime: 'image/jpeg'),
          isFalse);
      expect(
        ImageCompressor.worthCompressing(ImageCompressor.smallFloor,
            mime: 'image/jpeg'),
        isFalse,
      );
    });

    test('الصورة الكبيرة بتتضغط', () {
      expect(ImageCompressor.worthCompressing(2 * 1024 * 1024, mime: 'image/jpeg'),
          isTrue);
    });

    test('غير الصور مش بتتضغط', () {
      expect(ImageCompressor.worthCompressing(5 * 1024 * 1024, mime: 'application/pdf'),
          isFalse);
      // GIF متحرك: التحويل بيضيّع الأنيميشن.
      expect(ImageCompressor.worthCompressing(5 * 1024 * 1024, mime: 'image/gif'),
          isFalse);
    });

    test('الحجم صفر أو سالب مش بيتضغط', () {
      expect(ImageCompressor.worthCompressing(0, mime: 'image/jpeg'), isFalse);
      expect(ImageCompressor.worthCompressing(-5, mime: 'image/jpeg'), isFalse);
    });
  });

  group('ImageCompressor.keepOriginal', () {
    test('الناتج أكبر أو مساوي: الأصل بيكسب', () {
      expect(ImageCompressor.keepOriginal(original: 1000000, compressed: 1000000),
          isTrue);
      expect(ImageCompressor.keepOriginal(original: 1000000, compressed: 1200000),
          isTrue);
    });

    test('توفير أقل من ٥٪ مش مستاهل تغيير الصيغة', () {
      expect(ImageCompressor.keepOriginal(original: 1000000, compressed: 980000),
          isTrue);
    });

    test('توفير حقيقي: بناخد المضغوط', () {
      expect(ImageCompressor.keepOriginal(original: 1000000, compressed: 250000),
          isFalse);
    });

    test('ناتج فاضي بيعتبر فشل', () {
      expect(ImageCompressor.keepOriginal(original: 1000000, compressed: 0),
          isTrue);
    });
  });

  group('ImageCompressor.targetSize', () {
    test('صورة كبيرة أفقية: الضلع الأطول بيتحدد بالحد', () {
      final size = ImageCompressor.targetSize(4032, 3024);
      expect(size.width, ImageCompressor.maxEdge);
      expect(size.height, (3024 * ImageCompressor.maxEdge / 4032).round());
    });

    test('صورة كبيرة طولية: الضلع الأطول هو الطول', () {
      final size = ImageCompressor.targetSize(3024, 4032);
      expect(size.height, ImageCompressor.maxEdge);
      expect(size.width, (3024 * ImageCompressor.maxEdge / 4032).round());
    });

    test('مفيش تكبير لصورة أصغر من الحد', () {
      final size = ImageCompressor.targetSize(800, 600);
      expect(size.width, 800);
      expect(size.height, 600);
    });

    test('صورة بالظبط عند الحد بتفضل زي ما هي', () {
      final size = ImageCompressor.targetSize(ImageCompressor.maxEdge, 500);
      expect(size.width, ImageCompressor.maxEdge);
      expect(size.height, 500);
    });
  });

  group('ImageCompressor.nameFor', () {
    test('الامتداد بيتغير حسب الناتج', () {
      expect(ImageCompressor.nameFor('صورة_1.jpg', 'image/webp'),
          'صورة_1.webp');
      expect(ImageCompressor.nameFor('IMG_2034.HEIC', 'image/jpeg'),
          'IMG_2034.jpg');
    });

    test('اسم من غير نقطة بياخد الامتداد بس', () {
      expect(ImageCompressor.nameFor('photo', 'image/webp'), 'photo.webp');
    });
  });
}
