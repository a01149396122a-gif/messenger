import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/core/attachments/attachment_limits.dart';
import 'package:messenger/core/attachments/attachment_size_formatter.dart';

void main() {
  group('تنسيق الحجم', () {
    test('كيلو', () {
      expect(AttachmentSizeFormatter.format(0), '1\u00A0كيلو');
      expect(AttachmentSizeFormatter.format(500), '1\u00A0كيلو');
      expect(AttachmentSizeFormatter.format(1024), '1\u00A0كيلو');
      expect(AttachmentSizeFormatter.format(485 * 1024), '485\u00A0كيلو');
      expect(AttachmentSizeFormatter.format(1048575), '1024\u00A0كيلو');
    });

    test('ميجا برقم عشري واحد', () {
      expect(AttachmentSizeFormatter.format(1048576), '1.0\u00A0ميجا');
      expect(AttachmentSizeFormatter.format(12 * 1048576), '12.0\u00A0ميجا');
      expect(AttachmentSizeFormatter.format(18 * 1048576 + 400000), '18.4\u00A0ميجا');
    });

    test('حد 50 ميجا والتقريب لفوق', () {
      expect(AttachmentSizeFormatter.format(AttachmentLimits.maxBytes), '50.0\u00A0ميجا');
      // بايت واحد زيادة: لازم يبان أكبر من 50، مش 50.0
      expect(
        AttachmentSizeFormatter.format(AttachmentLimits.maxBytes + 1),
        '50.1\u00A0ميجا',
      );
    });

    test('جيجا', () {
      expect(AttachmentSizeFormatter.format(1073741824), '1.0\u00A0جيجا');
      expect(
        AttachmentSizeFormatter.format((1.4 * 1073741824).round()),
        '1.4\u00A0جيجا',
      );
    });

    test('مسافة غير قابلة للكسر وأرقام غربية', () {
      final text = AttachmentSizeFormatter.format(12 * 1048576);
      expect(text.contains('\u00A0'), isTrue);
      expect(RegExp(r'[٠-٩]').hasMatch(text), isFalse);
    });
  });

  group('الامتدادات المسموحة', () {
    test('القائمة البيضاء', () {
      expect(AttachmentLimits.allowedExtensions.length, 16);
      expect(AttachmentLimits.isAllowedExtension('صورة.JPG'), isTrue);
      expect(AttachmentLimits.isAllowedExtension('movie.mp4'), isTrue);
      expect(AttachmentLimits.isAllowedExtension('setup.exe'), isFalse);
      expect(AttachmentLimits.isAllowedExtension('بدون-امتداد'), isFalse);
      expect(AttachmentLimits.isAllowedExtension('ملف.'), isFalse);
    });
  });
}
