import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/media_size_note.dart';

void main() {
  String fmt(int bytes) => bytes >= 1048576
      ? '${(bytes / 1048576).toStringAsFixed(1)} م.ب'
      : '${(bytes / 1024).round()} ك.ب';

  test('توفير فوق ٥٠٪: السطر بيظهر', () {
    final note = imageSizeNote(
      size: 281 * 1024,
      originalSize: 4823449,
      format: fmt,
    );
    // الأرقام في الواجهة عربية-هندية (Ar.number)، والنسبة كمان.
    expect(note, '281 ك.ب بدل 4.6 م.ب · وفّرت ٩٤٪');
  });

  test('توفير ٥٠٪ بالظبط أو أقل: مفيش سطر', () {
    expect(imageSizeNote(size: 500, originalSize: 1000, format: fmt), isNull);
    expect(imageSizeNote(size: 510, originalSize: 1000, format: fmt), isNull);
  });

  test('صورة اتبعتت بالأصل أو أكبر: مفيش سطر', () {
    expect(imageSizeNote(size: 1000, originalSize: 1000, format: fmt), isNull);
    expect(imageSizeNote(size: 1200, originalSize: 1000, format: fmt), isNull);
    expect(imageSizeNote(size: 0, originalSize: 1000, format: fmt), isNull);
  });

  test('رسالة قديمة من غير أصل: مفيش سطر', () {
    expect(imageSizeNote(size: 200, originalSize: 0, format: fmt), isNull);
  });

  test('التوفير ٥١٪ بيظهر', () {
    expect(imageSizeNote(size: 490, originalSize: 1000, format: fmt), isNotNull);
  });
}
