// test-quality: منطق إعادة المحاولة بحت — بيعدّ النداءات على دالة مزروعة، مفيش واجهة ولا شبكة.
//
// العيب: دوسة واحدة على «حاول تاني» كانت بتطلّع ٤ نداءات `media-read-url`
// لنفس الملف. النداءات دي بتتضاعف في مكانين: محاولتين لكل تحميل (٤٠٠ مللي
// بينهم)، وتحميلين متتاليين للدوسة الواحدة. الملف ده بيقفل الأول، والتاني
// مقفول في `media_url_batch_test.dart`.
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/features/chat/cached_media_image.dart';

void main() {
  tearDown(() {
    MediaService.instance.lastSignedUrlFailure = null;
  });

  test('فشل جلسة (401): محاولة واحدة بس، مش اتنين', () async {
    int calls = 0;
    MediaService.instance.lastSignedUrlFailure =
        'read_url_failed: MediaReadFailure: read_url_401_not_signed_in';

    final String? url = await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return null;
      },
      'chat/c/u/p.jpg',
      null,
      delay: Duration.zero,
    );

    expect(url, isNull);
    expect(calls, 1, reason: '401 مش هينجح بإعادة المحاولة، فمفيش طلب زيادة');
  });

  test('فشل شبكة: المحاولة التانية لسه شغالة', () async {
    int calls = 0;
    MediaService.instance.lastSignedUrlFailure = 'read_url_network';

    final String? url = await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return calls == 2 ? 'https://cdn.example/p.jpg' : null;
      },
      'chat/c/u/p.jpg',
      null,
      delay: Duration.zero,
    );

    expect(calls, 2, reason: 'فشل شبكة بيستاهل محاولة تانية');
    expect(url, 'https://cdn.example/p.jpg');
  });
}
