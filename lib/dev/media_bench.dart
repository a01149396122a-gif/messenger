import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../data/image_compressor.dart';
import '../data/video_service.dart';

/// قياس حقيقي للضغط على الجهاز نفسه.
///
/// ليه موجود؟ أرقام الضغط على السيرفر (libwebp/x264) مش هي نفس أرقام
/// إنكودر الموبايل: MediaCodec مختلف في السرعة، و`Bitmap.compress` مختلف
/// في الحجم. الفايل ده بيشتغل جوه التطبيق على محاكي أندرويد حقيقي وبيطبع
/// الحجم قبل وبعد والوقت، عشان الأرقام اللي بنقولها للمستخدم تبقى مقيسة.
///
/// **مش بيتبني في النسخة العادية:** كله متلفلف في `MEDIA_BENCH`، والقيمة
/// دي بتتحدد وقت البناء (`--dart-define=MEDIA_BENCH=1`) فمفيش أي كود
/// بينفذ في الـAPK اللي بيتبعت للناس.
/// القيمة الخام من البناء. `bool.fromEnvironment` بيقرا "true"/"false" بس،
/// و`--dart-define=MEDIA_BENCH=1` كان بيرجع false من غير ما نعرف ليه —
/// فبنقبل الاتنين.
const String mediaBenchFlag = String.fromEnvironment('MEDIA_BENCH');
const bool mediaBenchEnabled =
    mediaBenchFlag == '1' || mediaBenchFlag == 'true';

/// بيطبع إن القياس متفعّل (أو إن البناء وصله علم مش مفهوم) — أول سطر
/// في اللوج بيقول على طول إذا كان الـdart-define وصل.
void reportBenchFlag() {
  if (mediaBenchFlag.isEmpty) return;
  debugPrint('MEDIA_BENCH flag=$mediaBenchFlag enabled=$mediaBenchEnabled');
}

/// مجلد العينات: الملفات بتتحط فيه من بره (adb push) قبل تشغيل التطبيق.
Future<Directory?> benchDir() async {
  try {
    final base = await getExternalStorageDirectory();
    if (base == null) return null;
    final dir = Directory('${base.path}/bench');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  } catch (error) {
    debugPrint('MEDIA_BENCH error: مجلد العينات مش متاح ($error)');
    return null;
  }
}

/// بيرجع الأبعاد من البايتات، أو null لو الملف مش صورة صالحة.
Future<({int width, int height})?> _decodeDims(Uint8List bytes) async {
  ui.Codec? codec;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final image = frame.image;
    final dims = (width: image.width, height: image.height);
    image.dispose();
    return dims;
  } catch (_) {
    return null;
  } finally {
    codec?.dispose();
  }
}

/// بيقيس ضغط صورة واحدة: الحجم قبل/بعد، الوقت، والأبعاد، وإن الناتج
/// بيفتح فعلاً كصورة.
Future<void> benchImage(File file) async {
  final originalBytes = await file.length();
  final before = await _decodeDims(await file.readAsBytes());
  final watch = Stopwatch()..start();
  final compressed = await ImageCompressor.compressFile(
    file: file,
    name: file.uri.pathSegments.last,
    mime: 'image/jpeg',
    size: originalBytes,
  );
  watch.stop();
  if (compressed == null) {
    debugPrint('MEDIA_BENCH image name=${file.uri.pathSegments.last} '
        'orig=$originalBytes out=skipped ms=${watch.elapsedMilliseconds} '
        'in=${before?.width}x${before?.height}');
    return;
  }
  final outFile = compressed.file!;
  final after = await _decodeDims(await outFile.readAsBytes());
  final saved = ((1 - compressed.size / originalBytes) * 100).toStringAsFixed(1);
  debugPrint('MEDIA_BENCH image name=${file.uri.pathSegments.last} '
      'orig=$originalBytes out=${compressed.size} saved=$saved% '
      'ms=${watch.elapsedMilliseconds} '
      'in=${before?.width}x${before?.height} '
      'out_dim=${after?.width}x${after?.height} '
      'decodes=${after != null}');
  try {
    await outFile.delete();
  } catch (_) {}
}

/// بيقيس ضغط فيديو واحد لـ720p.
Future<void> benchVideo(File file) async {
  final originalBytes = await file.length();
  final watch = Stopwatch()..start();
  final result = await VideoService.instance.compressTo720p(
    video: file,
    onProgress: (_) {},
  );
  watch.stop();
  if (result == null) {
    debugPrint('MEDIA_BENCH video name=${file.uri.pathSegments.last} '
        'orig=$originalBytes out=failed ms=${watch.elapsedMilliseconds}');
    return;
  }
  final saved = ((1 - result.size / originalBytes) * 100).toStringAsFixed(1);
  debugPrint('MEDIA_BENCH video name=${file.uri.pathSegments.last} '
      'orig=$originalBytes out=${result.size} saved=$saved% '
      'ms=${watch.elapsedMilliseconds} dur_ms=${result.duration?.inMilliseconds ?? 0}');
  await VideoService.instance.discard(result.file);
}

/// بيشغّل كل العينات الموجودة في المجلد.
Future<void> runMediaBench() async {
  reportBenchFlag();
  if (!mediaBenchEnabled) return;
  final dir = await benchDir();
  if (dir == null) return;
  final entries = dir.listSync().whereType<File>().toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  debugPrint('MEDIA_BENCH start files=${entries.length} dir=${dir.path}');
  for (final file in entries) {
    final lower = file.path.toLowerCase();
    try {
      if (lower.endsWith('.mp4') || lower.endsWith('.mov')) {
        await benchVideo(file);
      } else if (lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.png') ||
          lower.endsWith('.webp')) {
        await benchImage(file);
      }
    } catch (error) {
      debugPrint('MEDIA_BENCH error file=${file.path} $error');
    }
  }
  debugPrint('MEDIA_BENCH done');
}
