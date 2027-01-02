import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  late HttpServer server;
  late Directory scratch;
  late SupabaseClient client;
  late B2MediaStorage storage;
  late PickedMedia media;
  late List<String> calls;
  late String? uploadedPath;
  late int presignStatus;
  late Map<String, Object> presignBody;
  late int verifyStatus;
  late Map<String, Object> verifyBody;

  // فلتر flutter_test بيرد 400 على أي طلب، والاختبار ده بيفتح سيرفر
  // محلي ويرفع عليه فعلاً — لازم الفلتر يتشال.
  HttpOverrides? savedOverrides;

  setUp(() async {
    savedOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    calls = [];
    uploadedPath = null;
    presignStatus = 200;
    presignBody = {};
    verifyStatus = 200;
    verifyBody = {'ok': true, 'size': 3, 'limit_bytes': 10485760};
    scratch = await Directory.systemTemp.createTemp('messenger-verify-');
    final file = await File('${scratch.path}/probe.txt').writeAsString('abc');
    media =
        PickedMedia(file: file, name: 'probe.txt', mime: 'text/plain', size: 3);
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final origin = 'http://127.0.0.1:${server.port}';
    client = SupabaseClient(origin, 'local-test-key');
    storage = B2MediaStorage(client: client);
    server.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      final response = request.response;
      response.headers.contentType = ContentType.json;
      switch (request.uri.path) {
        case '/functions/v1/media-upload-url':
          calls.add('presign');
          final data = jsonDecode(body) as Map;
          uploadedPath = data['path'] as String;
          expect(data['size'], 3);
          expect(data['content_type'], 'text/plain');
          response.statusCode = presignStatus;
          response.write(jsonEncode(
              presignStatus == 200 ? {'url': '$origin/object'} : presignBody));
        case '/object':
          expect(request.method, 'PUT');
          expect(body, 'abc');
          calls.add('put');
        case '/functions/v1/media-verify':
          calls.add('verify');
          // media-verify بقى بيقارن الحجم المعلَن بالحقيقي، فالعميل
          // بيبعت `size` مع المسار (وإلا المقارنة مش ممكنة).
          expect(jsonDecode(body), {'path': uploadedPath, 'size': 3});
          response.statusCode = verifyStatus;
          response.write(jsonEncode(verifyBody));
        default:
          response.statusCode = 404;
      }
      await response.close();
    });
  });

  tearDown(() async {
    HttpOverrides.global = savedOverrides;
    await client.dispose();
    await server.close(force: true);
    await scratch.delete(recursive: true);
  });

  Future<String> upload() =>
      storage.upload(chatId: 'chat1', uid: 'user1', media: media);

  test('returns the path only after PUT and successful verify', () async {
    final path = await upload();
    expect(path, uploadedPath);
    expect(calls, ['presign', 'put', 'verify']);
  });

  test('byte-backed attachment uses PUT and the same verification gate',
      () async {
    final payload = PickedMedia.fromBytes(
      bytes: Uint8List.fromList(utf8.encode('abc')),
      name: 'probe.txt',
      mime: 'text/plain',
    );
    expect(payload.localFile, isNull);
    final path =
        await storage.upload(chatId: 'chat1', uid: 'user1', media: payload);
    expect(path, uploadedPath);
    expect(calls, ['presign', 'put', 'verify']);
  });

  test('verified oversize is a permanent size error', () async {
    verifyStatus = 413;
    verifyBody = {'ok': false, 'error': 'oversize_deleted', 'size': 20000000};
    await expectLater(upload(),
        throwsA(isA<MediaTooLarge>().having((e) => e.size, 'size', 20000000)));
    expect(calls, ['presign', 'put', 'verify']);
  });

  test('200 without ok true does not return an uploaded path', () async {
    verifyBody = {'ok': false};
    // التحقق بيرمي استثناء مطبوع (`MediaVerifyFailed`) مش `StateError`.
    await expectLater(upload(), throwsA(isA<MediaVerifyFailed>()));
    expect(calls, ['presign', 'put', 'verify']);
  });

  for (final entry in <(int, String, String)>[
    (400, 'missing_size', 'حجمه مش معروف'),
    (415, 'unsupported_type', 'النوع ده مش مسموح'),
    (403, 'invite_required', 'بكود دعوة'),
  ]) {
    test('presign ${entry.$2} is explained without sending a PUT', () async {
      presignStatus = entry.$1;
      presignBody = {'error': entry.$2};
      await expectLater(
          upload(),
          throwsA(isA<MediaUploadRejected>()
              .having((e) => e.message, 'message', contains(entry.$3))));
      expect(calls, ['presign']);
    });
  }
}
