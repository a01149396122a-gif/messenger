import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/video_service.dart';
import 'package:video_compress_next/video_compress_next.dart';

/// فيديو وهمي للاختبارات: البلاجن مش موجود على الـCI (مفيش MediaCodec)،
/// فبنحقن معلومات جاهزة و«إنكودر» بيرجّع ملف، والحكم كله على الأرقام
/// اللي بنحسبها قبل الإنكود.
VideoInfo infoOf({
  int width = 1920,
  int height = 1080,
  int fileSize = 60 * 1024 * 1024,
  int durationMs = 60000,
  int? bitrate = 8000000,
  double? frameRate = 30,
  bool hasAudio = true,
  String? videoMimeType = 'video/avc',
}) {
  return VideoInfo(
    path: '/tmp/does-not-matter.mp4',
    width: width,
    height: height,
    rotation: 0,
    duration: Duration(milliseconds: durationMs),
    fileSize: fileSize,
    hasAudio: hasAudio,
    bitrate: bitrate,
    frameRate: frameRate,
    videoMimeType: videoMimeType,
  );
}

void main() {
  late Directory scratch;

  setUp(() async {
    scratch = await Directory.systemTemp.createTemp('video_target_');
  });

  tearDown(() async {
    VideoService.debugInfoReader = null;
    VideoService.debugEncoder = null;
    try {
      if (await scratch.exists()) await scratch.delete(recursive: true);
    } catch (_) {
      // النظام بينضف لوحده
    }
  });

  /// ملف بحجم معيّن على القرص (الطول هو اللي بيتقرا).
  Future<File> fileOfSize(String name, int bytes) async {
    final file = File('${scratch.path}/$name');
    await file.writeAsBytes(List<int>.filled(bytes, 0));
    return file;
  }

  group('بِت ريت الأصل', () {
    test('من الملف لو بيقوله', () {
      expect(VideoService.originalBitrateOf(infoOf(bitrate: 4200000)), 4200000);
    });

    test('مش موجود: من الحجم ÷ المدة', () {
      // ٧.٥ ميجا ÷ ٦٠ ثانية = ١ ميجابت/ث
      final info = infoOf(bitrate: null, durationMs: 60000, fileSize: 7500000);
      expect(VideoService.originalBitrateOf(info), 1000000);
    });

    test('مدة صفر: null بدل قسمة على صفر', () {
      final info = infoOf(bitrate: null, durationMs: 0, fileSize: 1000);
      expect(VideoService.originalBitrateOf(info), isNull);
    });
  });

  group('الفيديو كفاية كده (alreadyEfficient)', () {
    test('720p و30 إطار وH.264/MP4 وبِت ريت قريب: يتخطى', () {
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 30,
          isH264Mp4: true,
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isTrue,
      );
    });

    test('حد التسامح 15% فوق الهدف', () {
      // (1.1M + 96k) × 1.15 = 1,375,400
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 24,
          isH264Mp4: true,
          sourceTotalBps: 1375400,
          hasAudio: true,
        ),
        isTrue,
      );
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 24,
          isH264Mp4: true,
          sourceTotalBps: 1375401,
          hasAudio: true,
        ),
        isFalse,
      );
    });

    test('الدقة أو الفريمات أكبر: بيكمّل للضغط', () {
      expect(
        VideoService.alreadyEfficient(
          shortSide: 1080,
          frameRate: 30,
          isH264Mp4: true,
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isFalse,
      );
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 60,
          isH264Mp4: true,
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isFalse,
      );
    });

    test('معدل الفريمات مش معروف: منقدرش نأكّد، فبنرمّز', () {
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: null,
          isH264Mp4: true,
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isFalse,
      );
    });

    test('HEVC أو MOV: بيكمّل للتوافق حتى لو خفيف', () {
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 30,
          isH264Mp4: false,
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isFalse,
      );
    });

    test('من غير صوت السقف أقل', () {
      // 1.1M × 1.15 = 1,265,000
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 30,
          isH264Mp4: true,
          sourceTotalBps: 1265000,
          hasAudio: false,
        ),
        isTrue,
      );
      expect(
        VideoService.alreadyEfficient(
          shortSide: 720,
          frameRate: 30,
          isH264Mp4: true,
          sourceTotalBps: 1265001,
          hasAudio: false,
        ),
        isFalse,
      );
    });
  });

  group('H.264 جوه MP4', () {
    test('mp4 + avc', () {
      expect(
        VideoService.isH264Mp4(path: '/x/clip.mp4', videoMimeType: 'video/avc'),
        isTrue,
      );
      expect(
        VideoService.isH264Mp4(path: '/x/CLIP.MP4', videoMimeType: 'VIDEO/AVC'),
        isTrue,
      );
    });

    test('mov أو hevc أو نوع مش معروف', () {
      expect(
        VideoService.isH264Mp4(path: '/x/clip.mov', videoMimeType: 'video/avc'),
        isFalse,
      );
      expect(
        VideoService.isH264Mp4(path: '/x/clip.mp4', videoMimeType: 'video/hevc'),
        isFalse,
      );
      expect(
        VideoService.isH264Mp4(path: '/x/clip.mp4', videoMimeType: null),
        isFalse,
      );
    });
  });

  group('بِت ريت الفيديو الهدف', () {
    test('الأصل الأثقل بينزل على السقف', () {
      // 8M − 96k = 7.904M × 0.85 = 6.718M ← أعلى من السقف
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 8000000,
          hasAudio: true,
        ),
        VideoService.targetVideoBitrate,
      );
    });

    test('الأصل اللي فوق السقف بشوية بينزل على السقف', () {
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 1600000,
          hasAudio: true,
        ),
        VideoService.targetVideoBitrate,
      );
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 2000000,
          hasAudio: true,
        ),
        VideoService.targetVideoBitrate,
      );
    });

    test('الأصل القريب جدًا من السقف: مفيش ترميز', () {
      // 1.2M: الناتج 938,400 + 96k = 1.034M من 1.2M = توفير 13.8% بس.
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 1200000,
          hasAudio: true,
        ),
        isNull,
      );
    });

    test('الصوت بيتشال من الإجمالي قبل الحساب', () {
      // تحويل توافق عشان نتخطى شرط الـ15% ونقيس أثر الصوت لوحده.
      final withAudio = VideoService.targetVideoBitrateFor(
        sourceTotalBps: 1200000,
        hasAudio: true,
        compatibilityTranscode: true,
      );
      final silent = VideoService.targetVideoBitrateFor(
        sourceTotalBps: 1200000,
        hasAudio: false,
        compatibilityTranscode: true,
      );
      // مع الصوت: (1.2M − 96k) × 0.85 = 938,400
      expect(withAudio, 938400);
      // من غيره: 1.2M × 0.85 = 1,020,000
      expect(silent, 1020000);
      expect(silent! > withAudio!, isTrue);
    });

    test('توفير أقل من 15%: مفيش ترميز', () {
      // 1080p حجمه ٣ ميجا ومدته ٦٠ ثانية = ٠.٤٢ ميجابت: الترميز مش
      // هيفرق حاجة والجودة هتوحش.
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 420000,
          hasAudio: true,
        ),
        isNull,
      );
    });

    test('تحويل للتوافق بيكمّل حتى لو المكسب قليل', () {
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 420000,
          hasAudio: true,
          compatibilityTranscode: true,
        ),
        275400,
      );
    });

    test('بِت ريت أقل من الحد الأدنى: مفيش ترميز', () {
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 150000,
          hasAudio: true,
        ),
        isNull,
      );
      expect(
        VideoService.targetVideoBitrateFor(
          sourceTotalBps: 90000,
          hasAudio: true,
        ),
        isNull,
      );
    });
  });

  group('أرضية الضغط', () {
    test('صغير ومقاسه صغير: يعدي زي ما هو', () {
      expect(
        VideoService.belowFloor(size: 2 * 1024 * 1024, shortSide: 720),
        isTrue,
      );
      expect(
        VideoService.belowFloor(size: VideoService.compressFloor, shortSide: 480),
        isTrue,
      );
    });

    test('كبير أو مقاسه كبير: بيكمّل', () {
      expect(
        VideoService.belowFloor(size: 2 * 1024 * 1024, shortSide: 1080),
        isFalse,
      );
      expect(
        VideoService.belowFloor(
          size: VideoService.compressFloor + 1,
          shortSide: 480,
        ),
        isFalse,
      );
    });

    test('أقصر ضلع هو الأصغر مش الارتفاع', () {
      expect(VideoService.shortSideOf(1920, 1080), 1080);
      expect(VideoService.shortSideOf(1080, 1920), 1080);
      expect(VideoService.shortSideOf(720, 720), 720);
    });
  });

  group('compressTo720p', () {
    test('فيديو كفاية كده بيرجع null من غير أي ترميز', () async {
      final input = await fileOfSize('light.mp4', 11 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(
            width: 1280,
            height: 720,
            bitrate: 1250000,
            frameRate: 30,
            durationMs: 60000,
            fileSize: 11 * 1024 * 1024,
          );
      var encoded = false;
      VideoService.debugEncoder = (_, __) async {
        encoded = true;
        return input;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(result, isNull);
      expect(encoded, isFalse, reason: 'مفيش إنكود لما مفيش فايدة منه');
    });

    test('فيديو كاميرا 1080p: بينزل على سقف الهدف', () async {
      final input = await fileOfSize('camera.mp4', 60 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(bitrate: 8000000);
      final output = await fileOfSize('out-camera.mp4', 8 * 1024 * 1024);
      int? askedBitrate;
      VideoService.debugEncoder = (_, bitrate) async {
        askedBitrate = bitrate;
        return output;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(askedBitrate, VideoService.targetVideoBitrate);
      expect(result, isNotNull);
      expect(result!.size, 8 * 1024 * 1024);
      expect(result.originalSize, 60 * 1024 * 1024);
      expect(result.fits, isTrue);
    });

    test('1080p خفيف (٠.٤٢ ميجابت): بيتخطى بدل ما يوحّش الجودة', () async {
      final input = await fileOfSize('tiny-1080.mp4', 3 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(
            width: 1920,
            height: 1080,
            bitrate: 420000,
            durationMs: 60000,
            fileSize: 3 * 1024 * 1024,
          );
      var encoded = false;
      VideoService.debugEncoder = (_, __) async {
        encoded = true;
        return input;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(result, isNull);
      expect(encoded, isFalse);
    });

    test('HEVC 720p خفيف: بيتحوّل للتوافق حتى من غير مكسب', () async {
      final input = await fileOfSize('hevc.mp4', 9 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(
            width: 1280,
            height: 720,
            bitrate: 1200000,
            frameRate: 30,
            durationMs: 60000,
            fileSize: 9 * 1024 * 1024,
            videoMimeType: 'video/hevc',
          );
      final output = await fileOfSize('out-hevc.mp4', 8 * 1024 * 1024);
      int? askedBitrate;
      VideoService.debugEncoder = (_, bitrate) async {
        askedBitrate = bitrate;
        return output;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(askedBitrate, 938400);
      expect(result, isNotNull);
    });

    test('معلومات الفيديو مش متاحة: الأصل هو اللي بيتبعت', () async {
      final input = await fileOfSize('broken.mp4', 20 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => null;
      var encoded = false;
      VideoService.debugEncoder = (_, __) async {
        encoded = true;
        return input;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(result, isNull);
      expect(encoded, isFalse);
    });

    test('بِت ريت ومدة مش معروفين: الأصل هو اللي بيتبعت', () async {
      final input = await fileOfSize('nodata.mp4', 20 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(
            bitrate: null,
            durationMs: 0,
            fileSize: 20 * 1024 * 1024,
          );
      var encoded = false;
      VideoService.debugEncoder = (_, __) async {
        encoded = true;
        return input;
      };

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(result, isNull);
      expect(encoded, isFalse);
    });

    test('فشل الإنكودر: الأصل بيكسب والكود بيكمّل', () async {
      final input = await fileOfSize('fail.mp4', 40 * 1024 * 1024);
      VideoService.debugInfoReader = (_) async => infoOf(bitrate: 8000000);
      VideoService.debugEncoder = (_, __) async => null;

      final result = await VideoService.instance.compressTo720p(
        video: input,
        onProgress: (_) {},
      );

      expect(result, isNull);
    });
  });
}
