import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';

/// حدود العميل لازم تطابق جدول السيرفر في **نفس الشجرة**.
///
/// العيب اللي بيحرسه: العميل كان بيصنّف فرعين بس (فيديو / الباقي)، فمستند
/// ٨٠ ميجا كان بيتقبل في التطبيق ويترفض على السيرفر بعد ما يرفع كله.
///
/// التست بيقرا `supabase/functions/_shared/media_limits.ts` من الشجرة —
/// مش أرقام مكتوبة هنا — فأي فرق بين الاتنين بيفشل فورًا.
///
/// flutter test test/media_limits_parity_test.dart
void main() {
  final String ts = File(
    'supabase/functions/_shared/media_limits.ts',
  ).readAsStringSync();

  int? serverConst(String name) {
    final RegExpMatch? m =
        RegExp('export const $name = (\\d+) \\* MB;').firstMatch(ts);
    if (m == null) return null;
    return int.parse(m.group(1)!) * 1024 * 1024;
  }

  test('حد الصور في العميل = السيرفر (ومنه GIF)', () {
    final int? imageMax = serverConst('IMAGE_MAX');
    expect(imageMax, isNotNull);
    // الصورة ليها حدها الخاص (١٥)؛ `maxUploadBytes` بقى سقف الأنواع
    // غير المعروفة (UNKNOWN_MAX = VIDEO_MAX) مش حد الصور.
    expect(MediaService.imageMaxBytes, imageMax);
    expect(MediaService.maxUploadBytes, serverConst('VIDEO_MAX'));
    expect(MediaService.limitFor(mime: 'image/jpeg'), imageMax);
    expect(MediaService.limitFor(mime: 'image/gif'), imageMax);
  });

  test('حدود الصوت والمستند متطابقة مع السيرفر', () {
    expect(MediaService.audioMaxBytes, serverConst('AUDIO_MAX'));
    expect(MediaService.docMaxBytes, serverConst('DOC_MAX'));
    expect(MediaService.textMaxBytes, serverConst('TEXT_MAX'));
    expect(MediaService.maxVideoBytes, serverConst('VIDEO_MAX'));
  });

  test('كل نوع في جدول السيرفر: العميل بيرجّع نفس الحد', () {
    final Map<String, int> byBucket = <String, int>{
      'IMAGE_MAX': MediaService.imageMaxBytes,
      'AUDIO_MAX': MediaService.audioMaxBytes,
      'DOC_MAX': MediaService.docMaxBytes,
      'TEXT_MAX': MediaService.textMaxBytes,
      'VIDEO_MAX': MediaService.maxVideoBytes,
    };
    final RegExp row = RegExp(r'\["([^"]+)", ([A-Z_]+)\]');
    var checked = 0;
    for (final RegExpMatch m in row.allMatches(ts)) {
      final int? expected = byBucket[m.group(2)!];
      if (expected == null) continue;
      checked++;
      expect(MediaService.limitFor(mime: m.group(1)!), expected,
          reason: 'النوع ${m.group(1)}: العميل والسيرفر مختلفين');
    }
    expect(checked, greaterThanOrEqualTo(10), reason: 'الجدول اتقرا فعلاً');
  });

  test('GIF في الجدولين (النوع والامتداد) — media-verify بيقيس بالامتداد', () {
    expect(ts.contains('["image/gif", IMAGE_MAX]'), isTrue);
    expect(ts.contains('["gif", "image/gif"]'), isTrue);
  });

  test('GIF بيتعالج كصورة متحركة، مش صورة عادية', () {
    // `planForImageName` بيرجّع asIs للـgif (مش transcode)، والنوع
    // بيتقرا من الامتداد — التحويل لـJPEG بيضيّع الحركة.
    expect(MediaService.planForImageName('x.gif'), ImagePickPlan.asIs);
    expect(
        MediaService.limitFor(mime: 'image/gif'), MediaService.imageMaxBytes);
  });
}
