// عطل: الفيديو بيقف عند ١٠٠٪. الرفع بيخلص، وبعدين `media-verify` بيرجع
// خطأ أو بيموت — والخطأ كان StateError عام، والواجهة كانت بتقول «فشل
// رفع الملف» من غير سبب (أو تسيب الشريط عند ١٠٠٪).
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';

void main() {
  test('فشل التأكيد ليه رسالة عربية محددة، مش عامة', () {
    expect(MediaVerifyFailed.message, contains('ما أكّدش'));
    expect(MediaVerifyFailed.message, isNot(contains('خطأ غير متوقع')));
  });

  test('فشل التأكيد مش فشل دائم: إعادة المحاولة مسموحة', () {
    const error = MediaVerifyFailed('status 500');
    expect(MediaService.isPermanentUploadError(error), isFalse);
    expect(MediaService.isFileFatalError(error), isFalse);
  });

  test('الرسالة بتحمل تفصيل تقني للّوج', () {
    const error = MediaVerifyFailed('status 500');
    expect(error.toString(), contains('status 500'));
    expect(const MediaVerifyFailed().toString(), 'MediaVerifyFailed');
  });

  test('كود not_found بيروح لرسالة «مش موجود على التخزين»', () {
    const error = MediaVerifyFailed(
      'not_found (status 404)',
      MediaVerifyFailure.notFound,
    );
    expect(error.userMessage, contains('مش موجود على التخزين'));
    // الكود التقني للّوج بس.
    expect(error.userMessage, isNot(contains('not_found')));
    expect(error.toString(), contains('not_found'));
  });

  test('كل أكواد media-verify مترجمة لنوع', () {
    expect(mediaVerifyFailureFrom('not_found'), MediaVerifyFailure.notFound);
    expect(mediaVerifyFailureFrom('storage_not_configured'),
        MediaVerifyFailure.notConfigured);
    expect(mediaVerifyFailureFrom('head_failed'), MediaVerifyFailure.headFailed);
    expect(mediaVerifyFailureFrom('not_a_member'), MediaVerifyFailure.notAllowed);
    expect(mediaVerifyFailureFrom('not_your_folder'),
        MediaVerifyFailure.notAllowed);
    expect(mediaVerifyFailureFrom('oversize_deleted'),
        MediaVerifyFailure.tooLarge);
    expect(mediaVerifyFailureFrom('حاجة_غريبة'), MediaVerifyFailure.unknown);
    expect(mediaVerifyFailureFrom(null), MediaVerifyFailure.unknown);
  });

  test('السبب غير المعروف بيرجع الرسالة العامة', () {
    expect(const MediaVerifyFailed().userMessage,
        MediaVerifyFailed.message);
  });
}
