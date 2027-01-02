import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/chat/cached_media_image.dart';

/// العيب: أول ما رسالة ميديا تظهر على الويب، `signedUrl` بترجع null (الجلسة
/// لسه بتترمّم)، و`_load` كانت ترجّع مصدر فاضي — والفقاعة كانت بترسم مربع
/// «صورة مكسورة» ~٤ ثواني قبل اللودر والفريم. المحاولة التانية بتخلي الحالة
/// «بيحمّل» لحد ما يبقى فيه فشل حقيقي.
void main() {
  test('محاولة أولى فاضية ومحاولة تانية بلينك: بنرجّع اللينك', () async {
    var calls = 0;
    final url = await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return calls == 1 ? null : 'https://cdn/x.gif';
      },
      'media/x.gif',
      'chat-media',
      delay: Duration.zero,
    );
    expect(calls, 2);
    expect(url, 'https://cdn/x.gif');
  });

  test('لينك من أول مرة: محاولة واحدة بس', () async {
    var calls = 0;
    final url = await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return 'https://cdn/y.gif';
      },
      'media/y.gif',
      null,
      delay: Duration.zero,
    );
    expect(calls, 1);
    expect(url, 'https://cdn/y.gif');
  });

  test('فشل في كل المحاولات: بيرجّع null بعد المحاولتين', () async {
    var calls = 0;
    final url = await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return null;
      },
      'media/z.gif',
      'chat-media',
      delay: Duration.zero,
    );
    expect(calls, CachedMediaImage.signedUrlAttempts);
    expect(url, isNull);
  });

  test('لينك فاضي (مش null) بيتعامل كفشل', () async {
    var calls = 0;
    await CachedMediaImage.signedUrlWithRetry(
      (String path, String? bucket) async {
        calls++;
        return '';
      },
      'media/w.gif',
      null,
      delay: Duration.zero,
    );
    expect(calls, CachedMediaImage.signedUrlAttempts);
  });
}
