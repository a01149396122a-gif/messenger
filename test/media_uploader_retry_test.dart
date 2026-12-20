import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_uploader.dart';

void main() {
  late HttpServer server;
  late Uri url;
  late int failuresLeft;
  late int requests;
  late int statusToReturn;
  late bool hang;

  setUp(() async {
    failuresLeft = 0;
    requests = 0;
    statusToReturn = 200;
    hang = false;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    url = Uri.parse('http://127.0.0.1:${server.port}/object');
    server.listen((request) async {
      requests++;
      await request.drain<void>();
      if (hang) {
        // محاكاة نت مقطوع: نقفل الاتصال بدون رد.
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      if (failuresLeft > 0) {
        failuresLeft--;
        final socket = await request.response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      request.response.statusCode = statusToReturn;
      request.response.write('{"fileId":"f1","contentLength":3}');
      await request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
  });

  const noDelay = <Duration>[Duration.zero, Duration.zero, Duration.zero];

  test('محاولة تفشل ثم تنجح: الرفع بيكمل من غير ما المستخدم يعمل حاجة',
      () async {
    failuresLeft = 1;
    final receipt = await const MediaUploader().put(
      url: url,
      headers: const <String, String>{'Content-Type': 'text/plain'},
      size: 3,
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      retryDelaysOverride: noDelay,
    );
    expect(receipt.ok, isTrue);
    expect(receipt.confirmedSize, 3);
    expect(requests, 2);
  });

  test('4 محاولات فاشلة = 3 إعادات وبعدها الخطأ بيطلع', () async {
    failuresLeft = 99;
    await expectLater(
      const MediaUploader().put(
        url: url,
        headers: const <String, String>{},
        size: 3,
        bytes: Uint8List.fromList(<int>[1, 2, 3]),
        retryDelaysOverride: noDelay,
      ),
      throwsA(isA<Object>()),
    );
    // محاولة أولى + 3 إعادات.
    expect(requests, 4);
  });

  test('رد 4xx مش بيتعاد (فشل دائم)', () async {
    statusToReturn = 413;
    final receipt = await const MediaUploader().put(
      url: url,
      headers: const <String, String>{},
      size: 3,
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      retryDelaysOverride: noDelay,
    );
    expect(receipt.status, 413);
    expect(requests, 1);
  });

  test('الإلغاء بيوقف الرفع قبل أي محاولة تانية', () async {
    failuresLeft = 99;
    final token = UploadCancelToken();
    final future = const MediaUploader().put(
      url: url,
      headers: const <String, String>{},
      size: 3,
      bytes: Uint8List.fromList(<int>[1, 2, 3]),
      cancel: token,
      retryDelaysOverride: const <Duration>[
        Duration(milliseconds: 300),
        Duration(milliseconds: 300),
        Duration(milliseconds: 300),
      ],
    );
    // بنلغي بعد ما أول محاولة تفشل.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    token.cancel();
    await expectLater(future, throwsA(isA<UploadCancelled>()));
  });

  test('ping بيرجع false على سيرفر مقفول وtrue على سيرفر شغال', () async {
    const uploader = MediaUploader();
    expect(await uploader.ping(url), isTrue);
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    expect(
      await uploader.ping(
        Uri.parse('http://127.0.0.1:$port/object'),
        timeout: const Duration(milliseconds: 300),
      ),
      isFalse,
    );
  });
}
