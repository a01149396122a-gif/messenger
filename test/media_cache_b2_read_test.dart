import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:messenger/data/media_cache.dart';
import 'package:messenger/data/media_storage.dart';

/// مزوّد تخزين وهمي: بيسجّل كل مسار اتطلب لينك ليه، وبيرجّع لينك لسيرفر
/// محلي بدل B2. لو مسار القراءة رجع لسوبابيز مباشرة، الاختبار هيفشل لأن
/// السيرفر الوهمي مش هيتنده خالص.
class _FakeStorage extends Fake implements MediaStorage {
  _FakeStorage(this.baseUrl);

  final String baseUrl;
  final List<String> readPaths = <String>[];

  @override
  Future<MediaUrl?> readUrl(String path) async {
    readPaths.add(path);
    return MediaUrl(
      url: '$baseUrl/$path',
      provider: 'b2',
      expiresAt: DateTime.now().add(const Duration(minutes: 15)),
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // flutter_test بيحط HttpOverrides بيرجّع 400 لكل طلب (عشان مفيش شبكة في
  // اختبارات الودجت). هنا عايزين سيرفر محلي حقيقي.
  setUpAll(() {
    HttpOverrides.global = null;
  });

  late Directory tmpDir;
  late HttpServer server;
  late Uint8List payload;
  late _FakeStorage fake;
  var served = 0;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('media_cache_b2_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmpDir.path,
    );

    payload = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
    served = 0;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      served++;
      request.response.add(payload);
      await request.response.close();
    });
    fake = _FakeStorage('http://127.0.0.1:${server.port}');
    MediaCache.storage = fake;
  });

  tearDown(() async {
    MediaCache.resetStorage();
    await server.close(force: true);
    try {
      await tmpDir.delete(recursive: true);
    } catch (_) {
      // اتمسح خلاص
    }
  });

  test('قراءة المرفق بتمر على MediaStorage.readUrl (B2) مش سوبابيز مباشرة',
      () async {
    const path = 'chat/chat1/user1/1700000000000_صورة.jpg';

    final file = await MediaCache.instance.get(path);

    // المسار اتطلب من المزوّد (B2) مرة واحدة…
    expect(fake.readPaths, <String>[path]);
    // …والبايتات نزلت من اللينك اللي رجّعه، واتحفظت على القرص.
    expect(file, isNotNull);
    expect(await file!.readAsBytes(), payload);
    expect(served, 1);
  });

  test('الملف اللي اتخزن بيتقرا من الكاش تاني من غير أي طلب جديد', () async {
    const path = 'chat/chat1/user1/1700000000001_صورة.jpg';

    final first = await MediaCache.instance.get(path);
    final second = await MediaCache.instance.get(path);

    expect(first, isNotNull);
    expect(second, isNotNull);
    expect(fake.readPaths, <String>[path]);
    expect(served, 1);
  });

  test('مسار فيديو بيتنزّل بنفس الطريق (getStreamed) من المزوّد', () async {
    const path = 'chat/chat1/user1/1700000000002_فيديو.mp4';

    final file = await MediaCache.instance.getStreamed(path);

    expect(fake.readPaths, <String>[path]);
    expect(file, isNotNull);
    expect(await file!.length(), payload.length);
  });

  test('باكت الملصقات لسه على سوبابيز — مش بيروح للمزوّد', () async {
    final file = await MediaCache.instance.get(
      'user1/pack1/sticker.webp',
      bucketId: MediaCache.stickerBucket,
    );

    expect(fake.readPaths, isEmpty);
    expect(file, isNull);
  });
}
