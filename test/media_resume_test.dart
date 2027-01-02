// استكمال التنزيل: الاتصال يقطع في النص، المحاولة الجاية تكمّل من مكانها
// (Range) بدل ما تبدأ من الصفر — والنسبة اللي المستخدم شايفها نسبة حقيقية.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeStorage implements MediaStorage {
  _FakeStorage(this.url);

  final String url;

  @override
  Future<String> upload({
    required String chatId,
    required String uid,
    required PickedMedia media,
    void Function(double progress)? onProgress,
    UploadCancelToken? cancel,
  }) async =>
      throw UnimplementedError();

  @override
  Future<MediaUrl?> readUrl(String path) async => MediaUrl(
        url: url,
        provider: 'test',
        expiresAt: DateTime.now().add(const Duration(minutes: 5)),
      );

  @override
  Future<List<int>?> download(String path) async => null;

  @override
  Future<void> delete(String path) async {}

  /// الطبقة دي مش بتكاش لينكات، فمفيش حاجة تتشال. (الواجهة بقت بتسأل
  /// الطبقة تنسى لينك محفوظ لما يرجع ٤٠٣ — الفيك ده مش بيكاش.)
  @override
  Future<void> forgetSignedUrl(String path) async {}

}

/// سيرفر HTTP خام: بيتحكم في البايتات اللي بتوصل وفي لحظة قطع الاتصال.
///
/// `HttpServer` مش بينفع هنا: لما الرد يقفل بأقل من الطول المعلن بيرمي قبل
/// ما يبعت أي بايت، فالقطع بيبان كأنه مفيش رد خالص.
class _RawServer {
  _RawServer._(this._socket, this._url);

  final ServerSocket _socket;
  final String _url;
  final List<String?> rangesSeen = <String?>[];

  static Future<_RawServer> start(List<int> body) async {
    final ServerSocket socket =
        await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final _RawServer server = _RawServer._(
      socket,
      'http://127.0.0.1:${socket.port}/clip.mp4',
    );
    socket.listen((Socket client) {
      final StringBuffer head = StringBuffer();
      late StreamSubscription<List<int>> sub;
      sub = client.listen((List<int> data) async {
        head.write(String.fromCharCodes(data));
        final String text = head.toString();
        if (!text.contains('\r\n\r\n')) return;
        await sub.cancel();
        final Match? range = RegExp(
          r'range: bytes=(\d+)-',
          caseSensitive: false,
        ).firstMatch(text);
        server.rangesSeen.add(range == null ? null : 'bytes=${range.group(1)}-');
        final int from = range == null ? 0 : int.parse(range.group(1)!);
        final List<int> chunk = range == null
            // أول محاولة: السيرفر قال ٦ بايت وبعت ٣ وقطع الاتصال.
            ? body.sublist(0, 3)
            : body.sublist(from);
        final String status = range == null
            ? 'HTTP/1.1 200 OK'
            : 'HTTP/1.1 206 Partial Content';
        client.add(<int>[
          ...('$status\r\n'
                  'Content-Length: ${range == null ? body.length : chunk.length}\r\n'
                  'Connection: close\r\n\r\n')
              .codeUnits,
          ...chunk,
        ]);
        await client.flush();
        client.destroy();
      });
    });
    return server;
  }

  String get url => _url;

  Future<void> close() => _socket.close();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('قطع النت في النص: المحاولة التانية بتكمّل بـRange مش من الأول',
      () async {
    // التنزيل بيتكلم HTTP حقيقي مع سيرفر محلي، فلازم نشيل اعتراض
    // flutter_test اللي بيرجّع ٤٠٠ لأي طلب.
    HttpOverrides.global = null;
    SharedPreferences.setMockInitialValues(<String, Object>{});

    const List<int> body = <int>[1, 2, 3, 4, 5, 6];
    final _RawServer server = await _RawServer.start(body);
    addTearDown(server.close);

    final Directory dir =
        await Directory.systemTemp.createTemp('media_resume_test');
    addTearDown(() => dir.delete(recursive: true));
    MediaCache.debugDir = dir;
    MediaCache.debugStorage = _FakeStorage(server.url);
    addTearDown(() {
      MediaCache.debugDir = null;
      MediaCache.debugStorage = null;
    });

    final List<double> progress = <double>[];
    final File? file = await MediaCache.instance.getStreamed(
      'chat-media/chat-1/me/clip.mp4',
      onProgress: progress.add,
    );

    expect(file, isNotNull, reason: 'المحاولة التانية كملت الملف');
    expect(await file!.readAsBytes(), body,
        reason: 'الملف النهائي كامل من غير بايتات مكررة أو ناقصة');
    expect(server.rangesSeen, <String?>[null, 'bytes=3-'],
        reason: 'المحاولة التانية طلبت الباقي بس من مكان القطع');
    expect(progress, isNotEmpty, reason: 'نسبة حقيقية، مش سبينر');
    expect(progress.every((double p) => p >= 0 && p <= 1), isTrue);
    expect(progress.last, closeTo(1, 0.001),
        reason: 'النسبة بتوصل ١٠٠٪ لما الملف يكمل');
  });
}
