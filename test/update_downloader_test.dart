import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/app_update.dart';
import 'package:messenger/data/update_downloader.dart';

/// سيرفر محلي بيحاكي صفحة الإصدارات: بيدعم Range وبيقدر يقطع الاتصال
/// في نص الملف عشان نتأكد إن التنزيل بيكمّل مش بيبدأ من الأول.
class _FakeServer {
  _FakeServer(this.bytes) {
    _server = HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  }

  final List<int> bytes;
  late final Future<HttpServer> _server;
  int requests = 0;
  int rangeRequests = 0;

  /// لو مش null، أول طلب بيتقطع بعد كذا بايت.
  int? cutAfter;

  String get sha => sha256.convert(bytes).toString();

  Future<Uri> start() async {
    final server = await _server;
    server.listen((request) async {
      requests++;
      final range = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      if (range != null && range.startsWith('bytes=')) {
        rangeRequests++;
        start = int.parse(range.substring(6).split('-').first);
      }
      final body = bytes.sublist(start);
      final response = request.response;
      response.statusCode = start > 0 ? 206 : 200;
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      response.headers.contentLength = body.length;
      if (start > 0) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-${bytes.length - 1}/${bytes.length}',
        );
      }
      final cut = cutAfter;
      cutAfter = null;
      if (cut != null && cut < body.length) {
        response.add(body.sublist(0, cut));
        await response.flush();
        // نقفل الاتصال في نص الملف: ده اللي بيحصل لما النت يقطع.
        final socket = await response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      response.add(body);
      await response.close();
    });
    return Uri.parse('http://${server.address.address}:${server.port}/app.apk');
  }

  Future<void> stop() async => (await _server).close(force: true);
}

AppUpdate _update(Uri url, {int? size, String? sha}) => AppUpdate(
      build: 150,
      version: '0.3.130',
      downloadUrl: url,
      notes: '',
      minSupportedBuild: 1,
      verification: UpdateVerification(
        source: UpdateVerificationSource.github,
        sizeBytes: size,
        sha256: sha,
      ),
    );

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('update-test');
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('بينزّل الملف ويتحقق من الحجم والبصمة', () async {
    final bytes = List<int>.generate(300 * 1024, (i) => i % 251);
    final server = _FakeServer(bytes);
    final url = await server.start();
    final downloader = UpdateDownloader(directory: () async => dir);

    final progress = <int>[];
    final file = await downloader.download(
      _update(url, size: bytes.length, sha: server.sha),
      onProgress: (received, total) => progress.add(received),
    );

    expect(await file.length(), bytes.length);
    expect(sha256.convert(await file.readAsBytes()).toString(), server.sha);
    expect(progress, isNotEmpty);
    expect(progress.last, bytes.length);
    await server.stop();
  });

  test('لو النت قطع بيكمّل من مكانه بطلب Range', () async {
    final bytes = List<int>.generate(400 * 1024, (i) => (i * 7) % 253);
    final server = _FakeServer(bytes);
    final url = await server.start();
    server.cutAfter = 150 * 1024;
    final downloader = UpdateDownloader(
      directory: () async => dir,
      maxAttempts: 2,
    );

    final file = await downloader.download(
      _update(url, size: bytes.length, sha: server.sha),
      onProgress: (_, __) {},
    );

    expect(await file.length(), bytes.length);
    expect(sha256.convert(await file.readAsBytes()).toString(), server.sha);
    expect(server.rangeRequests, greaterThan(0),
        reason: 'المحاولة التانية لازم تطلب باقي الملف مش الملف كله');
    await server.stop();
  });

  test('بصمة غلط بتوقف التثبيت وبتمسح الملف', () async {
    final bytes = List<int>.generate(64 * 1024, (i) => i % 199);
    final server = _FakeServer(bytes);
    final url = await server.start();
    final downloader = UpdateDownloader(directory: () async => dir);

    await expectLater(
      downloader.download(
        _update(url, size: bytes.length, sha: 'a' * 64),
        onProgress: (_, __) {},
      ),
      throwsA(isA<UpdateVerificationException>()),
    );

    final leftovers = await dir
        .list()
        .where((e) => e.path.contains('messenger-150'))
        .toList();
    expect(leftovers, isEmpty, reason: 'الملف الفاسد مش بيتساب على الجهاز');
    await server.stop();
  });

  test('حجم مش مطابق لللي منشور بيترفض', () async {
    final bytes = List<int>.generate(32 * 1024, (i) => i % 97);
    final server = _FakeServer(bytes);
    final url = await server.start();
    final downloader = UpdateDownloader(directory: () async => dir);

    await expectLater(
      downloader.download(
        _update(url, size: bytes.length + 100, sha: server.sha),
        onProgress: (_, __) {},
      ),
      throwsA(isA<UpdateVerificationException>()),
    );
    await server.stop();
  });

  test('الإلغاء بيوقف التنزيل من غير ما يمسح الجزئي', () async {
    final bytes = List<int>.generate(1024 * 1024, (i) => i % 241);
    final server = _FakeServer(bytes);
    final url = await server.start();
    final downloader = UpdateDownloader(directory: () async => dir);

    final future = downloader.download(
      _update(url, size: bytes.length, sha: server.sha),
      onProgress: (received, _) {
        if (received > 0) downloader.cancel();
      },
    );

    await expectLater(future, throwsA(isA<UpdateCancelled>()));
    final part = await downloader.partFile(_update(url));
    expect(await part.exists(), isTrue);
    await server.stop();
  });
}
