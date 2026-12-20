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
  late String putBody;
  late Map<String, Object> verifyBody;

  setUp(() async {
    calls = [];
    uploadedPath = null;
    presignStatus = 200;
    presignBody = {};
    verifyStatus = 200;
    putBody = '';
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
          response.write(putBody);
        case '/functions/v1/media-verify':
          calls.add('verify');
          expect(jsonDecode(body), {'path': uploadedPath});
          response.statusCode = verifyStatus;
          response.write(jsonEncode(verifyBody));
        default:
          response.statusCode = 404;
      }
      await response.close();
    });
  });

  tearDown(() async {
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
    await expectLater(upload(), throwsStateError);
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

  test('B2 upload receipt confirms the upload without a verify trip',
      () async {
    // B2 بيرجّع في جسم الـPUT نفسه fileId و contentLength، يعني السيرفر
    // قال إنه استلم نفس الحجم — مفيش داعي لرحلة تحقق تالتة.
    putBody = jsonEncode(<String, Object>{
      'fileId': '4_z_abc',
      'fileName': 'probe.txt',
      'contentLength': 3,
    });
    final path = await upload();
    expect(path, uploadedPath);
    expect(calls, ['presign', 'put']);
  });

  test('B2 receipt with a different size is not accepted as uploaded',
      () async {
    putBody = jsonEncode(<String, Object>{
      'fileId': '4_z_abc',
      'contentLength': 2,
    });
    await expectLater(upload(), throwsStateError);
    expect(calls, ['presign', 'put']);
  });

  test('progress reaches 100% for a file upload', () async {
    final seen = <int>[];
    await storage.upload(
      chatId: 'chat1',
      uid: 'user1',
      media: media,
      onProgress: (sent, total) {
        expect(total, 3);
        seen.add(sent);
      },
    );
    expect(seen.last, 3);
  });
}
