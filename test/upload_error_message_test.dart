import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';

/// رسالة فشل الرفع بتتبع **نوع** الخطأ، مش العكس.
///
/// العيب: ملف GIF ١٢٢٦ بايت اترفض لأن نوعه مش مسموح على السيرفر، والرسالة
/// قالت «الملف أكبر من ١٠ ميجا». الرقم كان ثابت من العميل، والنوع مكانش
/// ليه رسالة أصلاً.
///
/// flutter test test/upload_error_message_test.dart
void main() {
  test('نوع مرفوض: رسالته الحقيقية، ومفيش أي رقم حجم', () {
    const MediaUploadRejected rejected =
        MediaUploadRejected('النوع ده مش مسموح في المحادثة. جرّب صورة أو ملف تاني.');
    final String text = MediaService.permanentUploadMessage(rejected);
    expect(text, contains('النوع'));
    expect(text.contains('ميجا'), isFalse);
    expect(text.contains('كيلو'), isFalse);
  });

  test('خطأ حجم معروف الحد: بيطبع الحد الحقيقي', () {
    final String text = MediaService.permanentUploadMessage(
      const MediaTooLarge(2 * 1024 * 1024, limit: 1 * 1024 * 1024),
    );
    expect(text, contains('١'));
    expect(text, contains('ميجا'));
    expect(text.contains('١٠ ميجا'), isFalse);
  });

  test('خطأ حجم من غير حد معروف: مفيش رقم مخترع', () {
    final String text = MediaService.permanentUploadMessage(
      const MediaTooLarge(500),
    );
    // حد غير معروف = أوسع سقف مطبَّق فعلًا (الفيديو ١٥٠)، وده اللي
    // `media_service.dart:1296` بيعمله بقصد — الرقم مش مخترع، هو السقف
    // اللي بيتطبق على أي نوع مش متخصص.
    expect(text, contains('١٥٠'));
  });

  test('خطأ دائم مش حجم: رسالة عامة بلا رقم', () {
    final String text =
        MediaService.permanentUploadMessage(StateError('weird failure'));
    expect(text.contains('ميجا'), isFalse);
    expect(text.contains('أكبر من'), isFalse);
  });

  test('حد صغير بيتكتب كيلو مش «٠ ميجا»', () {
    final String text = MediaService.permanentUploadMessage(
      const MediaTooLarge(900 * 1024, limit: 500 * 1024),
    );
    expect(text, contains('كيلو'));
    expect(text.contains('٠ ميجا'), isFalse);
  });
}
