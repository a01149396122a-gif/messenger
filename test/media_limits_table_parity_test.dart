import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';

/// جدول حدود الميديا: مصدر واحد، والسيرفر والعميل لازم يقولوا نفس الرقم.
///
/// العيب اللي التست ده بيمنعه: العميل كان بيسمح بـ٢٠٠ ميجا للصورة والسيرفر
/// بيرفض فوق ١٥. صورة ١٦ ميجا كانت بتعدّي الفحص المحلي، تترفع كلها،
/// وبعدين السيرفر يرد ٤١٣ — والمستخدم يستنى تحميل عشان ياخد رفض، برسالة
/// فيها رقم مش موجود في التطبيق.
const int _mb = 1024 * 1024;

/// بيقرا `IMAGE_MAX`/`AUDIO_MAX`/… من ملف السيرفر نفسه.
int? _serverLimit(String name) {
  final File file = File('supabase/functions/_shared/media_limits.ts');
  if (!file.existsSync()) return null;
  final RegExp re = RegExp('export const $name = (\\d+) \\* MB;');
  final RegExpMatch? m = re.firstMatch(file.readAsStringSync());
  if (m == null) return null;
  return int.parse(m.group(1)!) * _mb;
}

void main() {
  test('حد الصورة في العميل = حد السيرفر', () {
    expect(MediaService.imageMaxBytes, 15 * _mb);
    final int? server = _serverLimit('IMAGE_MAX');
    expect(server, isNotNull, reason: 'IMAGE_MAX مش موجود في media_limits.ts');
    expect(MediaService.imageMaxBytes, server);
  });

  test('الصوت والمستند والنص والفيديو مطابقين للسيرفر', () {
    expect(MediaService.audioMaxBytes, _serverLimit('AUDIO_MAX'));
    expect(MediaService.docMaxBytes, _serverLimit('DOC_MAX'));
    expect(MediaService.textMaxBytes, _serverLimit('TEXT_MAX'));
    expect(MediaService.maxVideoBytes, _serverLimit('VIDEO_MAX'));
  });

  test('limitFor بيرجّع حد النوع الصح', () {
    expect(MediaService.limitFor(mime: 'image/jpeg'), 15 * _mb);
    expect(MediaService.limitFor(mime: 'image/gif'), 15 * _mb);
    expect(MediaService.limitFor(mime: 'audio/mp4'), 25 * _mb);
    expect(MediaService.limitFor(mime: 'application/pdf'), 50 * _mb);
    expect(MediaService.limitFor(mime: 'text/plain'), 5 * _mb);
    expect(MediaService.limitFor(mime: 'video/mp4'), 150 * _mb);
    expect(MediaService.limitFor(mime: 'application/zip'), 150 * _mb,
        reason: 'نوع مش معروف = أوسع سقف (UNKNOWN_MAX)');
  });

  test('صورة ١٤ ميجا تعدّي و١٦ تترفض قبل الرفع', () {
    const int fourteen = 14 * _mb;
    const int sixteen = 16 * _mb;
    expect(fourteen <= MediaService.limitFor(mime: 'image/png'), isTrue);
    expect(sixteen <= MediaService.limitFor(mime: 'image/png'), isFalse);
  });

  test('فيديو ١٤٠ يعدّي وPDF ٤٠ يعدّي', () {
    expect(140 * _mb <= MediaService.limitFor(mime: 'video/mp4'), isTrue);
    expect(40 * _mb <= MediaService.limitFor(mime: 'application/pdf'), isTrue);
  });

  test('ترتيب المسار: تحويل قبل فحص حد الصورة', () {
    // الخام بيتقاس بالسقف العام، والناتج هو اللي بيتقاس بحد الصورة. لو
    // اتعكسوا، HEIC ٢٠ ميجا بيتحوّل ٣ ميجا كان بيترفض بحد الـ١٥.
    final String src = File('lib/data/media_service.dart').readAsStringSync();
    final int transcode = src.indexOf('ImageCompressor.toJpeg(');
    expect(transcode, greaterThan(0));
    final String before =
        src.substring(transcode - 900 < 0 ? 0 : transcode - 900, transcode);
    expect(before, contains('originalSize > rawImageMaxBytes'),
        reason: 'فحص الخام لازم يكون بالسقف العام مش بحد الصورة');
    final int afterLimit = src.indexOf('converted.size > imageMaxBytes');
    expect(afterLimit, greaterThan(transcode),
        reason: 'الناتج هو اللي بيتقاس بحد الصورة، وبعد التحويل');
  });

  test('الرسالة بتطبع حد النوع مش رقم ثابت', () {
    final String imageMsg = MediaService.permanentUploadMessage(
      MediaTooLarge(16 * _mb, limit: MediaService.imageMaxBytes),
    );
    final String videoMsg = MediaService.permanentUploadMessage(
      MediaTooLarge(200 * _mb, limit: MediaService.maxVideoBytes),
    );
    // ignore: avoid_print
    print('LIMITS image="$imageMsg" video="$videoMsg"');
    // الأرقام في الرسالة عربية (Ar.number): ١٥ و١٥٠.
    expect(imageMsg, contains('١٥'));
    expect(imageMsg, isNot(contains('١٥٠')));
    expect(videoMsg, contains('١٥٠'));
  });
}
