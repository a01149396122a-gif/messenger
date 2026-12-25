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
}
