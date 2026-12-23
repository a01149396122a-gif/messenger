import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_storage.dart';

/// الباك إند بيرفض مسارات فيها `?` `#` `%` `\` أو محارف تحكّم أو مقطع
/// نقطي — واسم الملف بيدخل المسار، فالتنظيف لازم يحصل قبل بناء المسار.
void main() {
  group('sanitizeUploadName', () {
    test('اسم فيه # ما يدخلش المسار', () {
      final String safe = B2MediaStorage.sanitizeUploadName('report#1.pdf');
      expect(safe.contains('#'), isFalse);
      expect(safe.endsWith('.pdf'), isTrue);
    });

    test('اسم فيه % ما يدخلش المسار', () {
      final String safe = B2MediaStorage.sanitizeUploadName('tax%2024.pdf');
      expect(safe.contains('%'), isFalse);
      expect(safe.endsWith('.pdf'), isTrue);
    });

    test('اسم فيه ? ما يدخلش المسار', () {
      final String safe = B2MediaStorage.sanitizeUploadName('what?.png');
      expect(safe.contains('?'), isFalse);
      expect(safe.endsWith('.png'), isTrue);
    });

    test('اسم فيه backslash ما يدخلش المسار', () {
      final String safe = B2MediaStorage.sanitizeUploadName(r'folder\photo.jpg');
      expect(safe.contains(r'\'), isFalse);
      expect(safe.endsWith('.jpg'), isTrue);
    });

    test('اسم نقط بس ما يبقاش مقطع نقطي', () {
      final String safe = B2MediaStorage.sanitizeUploadName('...');
      expect(safe, isNot('.'));
      expect(safe, isNot('..'));
      expect(safe.isEmpty, isFalse);
    });

    test('اسم عادي ما يتغيّرش', () {
      expect(B2MediaStorage.sanitizeUploadName('report.pdf'), 'report.pdf');
    });

    test('محارف التحكّم بتتشال', () {
      final String safe = B2MediaStorage.sanitizeUploadName('a\u0000b\u001fc.txt');
      expect(safe.contains('\u0000'), isFalse);
      expect(safe.contains('\u001f'), isFalse);
      expect(safe.endsWith('.txt'), isTrue);
    });

    test('المسار الكامل نضيف', () {
      final String path = B2MediaStorage.pathFor(
        chatId: 'c1',
        uid: 'u1',
        name: 'report#1.pdf',
      );
      expect(path.contains('#'), isFalse);
      expect(path.endsWith('.pdf'), isTrue);
      expect(path.startsWith('chat/c1/u1/'), isTrue);
    });
  });
}
