import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/theme/app_theme.dart';

/// قياس إعادة الفتح بعد إقلاع بارد حقيقي.
///
/// العملية جديدة: خريطة «الملفات الموجودة في الرام» فاضية وكاش الصور في
/// الرام فاضي، زي التطبيق بعد Force Stop. اللي دافي هو القرص بس.
const String _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAIAAABLbSncAAAAEUlEQVR4nGM4ISeHFTEMLQkAkL9BAbKfPiIAAAAASUVORK5CYII=';

late Directory dir;
final List<String> paths = <String>[for (var i = 0; i < 8; i++) 'chat/u1/img$i.jpg'];

Widget screen(List<String> shown) => MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: ListView(
          children: <Widget>[
            for (final p in shown)
              CachedMediaImage(path: p, width: 120, height: 120),
          ],
        ),
      ),
    );

void report(String phase) {
  // ignore: avoid_print
  print('MEASURE|$phase|mounts=${CachedMediaImage.debugMounts}'
      '|loads=${CachedMediaImage.debugLoads}'
      '|lookups=${MediaCache.debugLookups}'
      '|diskReads=${MediaCache.debugDiskReads}'
      '|decodes=${CachedMediaImage.debugDecodes}'
      '|placeholderFrames=${CachedMediaImage.debugPlaceholderFrames}'
      '|downloads=${MediaCache.debugDownloads}');
}

void main() {
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('media_cold');
    MediaCache.debugDir = dir;
    final bytes = base64Decode(_pngBase64);
    for (final p in paths) {
      await File('${dir.path}/${MediaCache.storageKeyFor(p, null)}.bin')
          .writeAsBytes(bytes);
    }
  });

  tearDown(() async {
    MediaCache.debugDir = null;
    try {
      await dir.delete(recursive: true);
    } catch (_) {}
  });

  testWidgets('cold start vs same session', (tester) async {
    Future<void> settle() async {
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        // runAsync: القرص والفك حقيقيين، والزمن الوهمي في الاختبار
        // مش بيخلّي future بتاع ملف يخلص.
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 20));
      }
    }

    // ── إقلاع بارد: أول فتح للشات ──
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    MediaCache.debugReset();
    CachedMediaImage.debugReset();
    await tester.pumpWidget(screen(paths.sublist(0, 3)));
    await settle();
    report('cold_first_open_3_images');

    // ── نفس الجلسة: قفل الشات وفتحه تاني ──
    MediaCache.debugReset();
    CachedMediaImage.debugReset();
    await tester.pumpWidget(screen(<String>[]));
    await settle();
    await tester.pumpWidget(screen(paths.sublist(0, 3)));
    await settle();
    report('same_session_reopen_3_images');

    // ── نفس الجلسة: ٣ صور جديدة أول مرة (سكرول) ──
    MediaCache.debugReset();
    CachedMediaImage.debugReset();
    await tester.pumpWidget(screen(paths.sublist(3, 6)));
    await settle();
    report('same_session_new_3_images');
  });
}
