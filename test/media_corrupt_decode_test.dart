// الملف التالف: التنزيل بينجح والفك هو اللي بيفشل.
//
// قبل التعديل السبب اللي كان بيوصل الفقاعة كان null، فيتصنّف «مجهول» =
// قابل لإعادة المحاولة، والدوس على «حاول تاني» بينزّل نفس البايتات التالفة
// تاني — حلقة مالهاش آخر. بعد التعديل فشل الفك بيقول «تلف»: نص «الملف تلف»
// ومن غير إعادة محاولة، ومحاولة تنزيل واحدة بس.
//
// بيتشغل بـ: flutter test test/media_corrupt_decode_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_failure.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/features/chat/cached_media_image.dart';
import 'package:messenger/theme/app_theme.dart';

/// تخزين بيرجّع بايتات مش صورة: التنزيل بينجح، والفك بيفشل.
class _CorruptBytes implements MediaStorage {
  int downloads = 0;

  @override
  Future<List<int>?> download(String path) async {
    downloads++;
    return <int>[0x00, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07];
  }

  @override
  Future<MediaUrl?> readUrl(String path) async => null;

  @override
  Future<void> delete(String path) async {}

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      throw UnimplementedError();
}

Widget _wrap(Widget child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? c) => Directionality(
        textDirection: TextDirection.rtl,
        child: c ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ملف تالف: السبب «تلف»، مفيش إعادة محاولة، ومحاولة واحدة',
      (WidgetTester tester) async {
    final Directory dir =
        await Directory.systemTemp.createTemp('kokly-corrupt-');
    MediaCache.debugDir = dir;
    final _CorruptBytes storage = _CorruptBytes();
    MediaCache.debugStorage = storage;
    addTearDown(() async {
      MediaCache.debugDir = null;
      MediaCache.debugStorage = null;
      try {
        await dir.delete(recursive: true);
      } catch (_) {
        // اتمسح خلاص
      }
    });

    String? seen;
    await tester.pumpWidget(_wrap(CachedMediaImage(
      path: 'broken.jpg',
      bucket: 'chat-media',
      width: 120,
      height: 120,
      alwaysLoad: true,
      errorBuilder: (BuildContext ctx, String? reason) {
        seen = reason;
        return const SizedBox(width: 120, height: 120);
      },
    )));

    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(seen, 'corrupt',
        reason: 'فشل فك صورة تالفة لازم يتصنّف تلف، مش مجهول');
    expect(classifyMediaFailure(seen), MediaFailureKind.corrupt);
    expect(mediaFailureRetryable(classifyMediaFailure(seen)), isFalse,
        reason: 'إعادة المحاولة بتنزّل نفس التالف');
    expect(mediaFailureLabel(MediaFailureKind.corrupt), 'الملف تلف');
    expect(storage.downloads, lessThanOrEqualTo(2),
        reason: 'أكتر من محاولة تنزيل واحدة = حلقة');
    expect(tester.takeException(), isNull);
  });
}
