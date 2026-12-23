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

  group('asciiStorageKey', () {
    test('اسم عربي بالكامل: المفتاح ASCII ومحتفظ بالامتداد', () {
      final String key = asciiStorageKey('تقرير الإجازة.pdf');
      expect(key.codeUnits.every((int c) => c < 128), isTrue);
      expect(RegExp(r'^\d+_\d+_[a-z0-9]{8}\.pdf$').hasMatch(key), isTrue);
    });

    test('مسار المحادثة شكله ما اتغيّرش', () {
      final String path = B2MediaStorage.pathFor(
        chatId: 'c1',
        uid: 'u1',
        name: 'تقرير الإجازة.pdf',
      );
      final List<String> parts = path.split('/');
      expect(parts.length, 4);
      expect(parts[0], 'chat');
      expect(parts[1], 'c1');
      expect(parts[2], 'u1');
      expect(path.codeUnits.every((int c) => c < 128), isTrue);
      expect(parts.last.endsWith('.pdf'), isTrue);
    });

    test('اسم من غير امتداد بياخد bin', () {
      final String key = asciiStorageKey('تقرير');
      expect(key.endsWith('.bin'), isTrue);
      expect(key.codeUnits.every((int c) => c < 128), isTrue);
    });

    test('مفتاحين ورا بعض مش متطابقين', () {
      expect(asciiStorageKey('a.pdf'), isNot(asciiStorageKey('a.pdf')));
    });
  });
}
