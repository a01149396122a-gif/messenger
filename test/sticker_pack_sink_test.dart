import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('attachPack repeats are conflict-ignored, not duplicate inserts', () async {
    final HttpOverrides? savedOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final HttpServer server =
        await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final List<String> installed = <String>[];
    final List<Uri> requests = <Uri>[];
    final List<String> preferences = <String>[];

    server.listen((HttpRequest request) async {
      final String body = await utf8.decoder.bind(request).join();
      requests.add(request.uri);
      preferences.add(request.headers.value('prefer') ?? '');
      final Map<String, dynamic> row =
          jsonDecode(body) as Map<String, dynamic>;
      final String key = '${row['user_id']}/${row['pack_id']}';
      if (!installed.contains(key)) installed.add(key);
      request.response
        ..statusCode = HttpStatus.created
        ..headers.contentType = ContentType.json
        ..write('[]');
      await request.response.close();
    });

    final SupabaseClient client = SupabaseClient(
      'http://127.0.0.1:${server.port}',
      'test-key',
    );
    try {
      final SupabaseStickerPackSink sink =
          SupabaseStickerPackSink(client: client);
      await sink.attachPack(userId: 'user-1', packId: 'pack-1');
      await sink.attachPack(userId: 'user-1', packId: 'pack-1');

      expect(installed, <String>['user-1/pack-1']);
      expect(requests, hasLength(2));
      for (final Uri request in requests) {
        expect(request.path, '/rest/v1/user_sticker_packs');
        expect(request.queryParameters['on_conflict'], 'user_id,pack_id');
      }
      expect(
        preferences.every((String value) =>
            value.toLowerCase().contains('resolution=ignore-duplicates')),
        isTrue,
      );
    } finally {
      await client.dispose();
      await server.close(force: true);
      HttpOverrides.global = savedOverrides;
    }
  });
}
