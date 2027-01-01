import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/data/stickers/local_sticker_upload.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const String _userA = '10000000-0000-4000-8000-000000000001';
const String _userB = '10000000-0000-4000-8000-000000000002';
const String _packA = '20000000-0000-4000-8000-000000000001';
const String _packB = '20000000-0000-4000-8000-000000000002';

// Fixture bytes exercise the header validator only, not WebP decoding.
Uint8List _webp512() {
  final bytes = Uint8List(4096);
  bytes.setRange(0, 4, 'RIFF'.codeUnits);
  bytes.setRange(8, 12, 'WEBP'.codeUnits);
  bytes.setRange(12, 16, 'VP8X'.codeUnits);
  bytes[24] = 0xFF;
  bytes[25] = 0x01;
  bytes[27] = 0xFF;
  bytes[28] = 0x01;
  return bytes;
}

Future<void> _signIn(SupabaseClient client, String userId) async {
  final Session session = Session(
    accessToken: 'token-$userId',
    tokenType: 'bearer',
    refreshToken: 'refresh-$userId',
    expiresIn: 3600,
    user: User(
      id: userId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: DateTime.utc(2026).toIso8601String(),
    ),
  );
  await client.auth.recoverSession(jsonEncode(session.toJson()));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('recent local sticker recovers its path and upload cache is per account',
      () async {
    final HttpOverrides? savedOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final HttpServer server =
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final Map<String, String> packsByUser = <String, String>{};
    final List<Map<String, dynamic>> stickerRows = <Map<String, dynamic>>[];
    final List<String> objectPaths = <String>[];
    final List<String> mimeTypes = <String>[];
    final List<String> upsertHeaders = <String>[];

    server.listen((HttpRequest request) async {
      final BytesBuilder builder = await request.fold<BytesBuilder>(
        BytesBuilder(),
        (BytesBuilder acc, List<int> chunk) => acc..add(chunk),
      );
      final Uint8List body = builder.takeBytes();
      final String path = request.uri.path;
      request.response.headers.contentType = ContentType.json;

      if (path == '/rest/v1/sticker_packs') {
        final Map<String, dynamic> row =
            jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
        final String owner = row['owner_id'] as String;
        final String pack = owner == _userA ? _packA : _packB;
        packsByUser[owner] = pack;
        request.response
          ..statusCode = HttpStatus.created
          ..headers.contentType = ContentType(
            'application',
            'vnd.pgrst.object+json',
          )
          ..write(jsonEncode(<String, String>{'id': pack}));
      } else if (path == '/rest/v1/user_sticker_packs') {
        request.response
          ..statusCode = HttpStatus.created
          ..write('[]');
      } else if (path == '/rest/v1/stickers' && request.method == 'GET') {
        request.response
          ..statusCode = HttpStatus.ok
          ..write('[]');
      } else if (path == '/rest/v1/stickers' && request.method == 'POST') {
        stickerRows.add(jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
        request.response
          ..statusCode = HttpStatus.created
          ..write('[]');
      } else if (path.startsWith('/storage/v1/object/stickers/')) {
        objectPaths.add(path.substring('/storage/v1/object/stickers/'.length));
        // الرفع بيروح multipart، فالنوع الحقيقي للملف في هيدر الجزء نفسه
        // مش في content-type الطلب (اللي بيكون multipart/form-data).
        final String raw = utf8.decode(body, allowMalformed: true);
        final RegExpMatch? partType = RegExp(
          r'content-type:\s*([^\r\n]+)',
          caseSensitive: false,
        ).firstMatch(raw);
        mimeTypes.add(partType?.group(1)?.trim() ?? '');
        upsertHeaders.add(request.headers.value('x-upsert') ?? '');
        request.response
          ..statusCode = HttpStatus.ok
          ..write(jsonEncode(<String, String>{
            'Key': path.substring('/storage/v1/object/'.length),
          }));
      } else {
        request.response
          ..statusCode = HttpStatus.notFound
          ..write('{"message":"not found"}');
      }
      await request.response.close();
    });

    final SupabaseClient client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-key',
    );
    final Directory temp = await Directory.systemTemp.createTemp('sticker-');
    try {
      final Directory packDir = Directory('${temp.path}/stickers/local-pack')
        ..createSync(recursive: true);
      final Uint8List webp = _webp512();
      final File localFile = File('${packDir.path}/cat.webp')
        ..writeAsBytesSync(webp);
      final StickerItem recent = StickerItem(
        id: 'local:local-pack:cat.webp',
        path: localFile.path,
      );
      final LocalStickerUpload uploader = LocalStickerUpload(client: client);

      await _signIn(client, _userA);
      final uploadedA = await uploader.ensureUploaded(recent);
      expect(uploadedA, isNotNull);
      expect(uploadedA!.path, startsWith('$_userA/$_packA/'));

      await _signIn(client, _userB);
      final uploadedB = await uploader.ensureUploaded(recent);
      expect(uploadedB, isNotNull);
      expect(uploadedB!.path, startsWith('$_userB/$_packB/'));

      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(packsByUser.keys.toSet(), <String>{_userA, _userB});
      expect(objectPaths, hasLength(2));
      expect(objectPaths.every((String path) => path.endsWith('_cat.webp')),
          isTrue);
      expect(mimeTypes, <String>['image/webp', 'image/webp']);
      expect(
        upsertHeaders.every((String value) => value.toLowerCase() != 'true'),
        isTrue,
      );
      expect(stickerRows, hasLength(2));
      expect(stickerRows.map((row) => row['position']).toSet(), <int>{0});
    } finally {
      await client.dispose();
      await server.close(force: true);
      await temp.delete(recursive: true);
      HttpOverrides.global = savedOverrides;
    }
  });
}
