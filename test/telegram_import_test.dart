import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/stickers/sticker_repository.dart';
import 'package:messenger/data/stickers/telegram_pack_link.dart';
import 'package:messenger/data/stickers/telegram_sticker_service.dart';

/// مصدر مزيّف: بيرجّع حزمة جاهزة أو بيرمي الخطأ اللي الاختبار عايزه.
class _FakeSource implements TelegramPackSource {
  _FakeSource(this._result);

  final Object _result;
  int calls = 0;
  String? lastName;

  @override
  Future<TelegramPackPreview> fetch(String setName) async {
    calls += 1;
    lastName = setName;
    if (_result is TelegramImportException) throw _result;
    return _result as TelegramPackPreview;
  }
}

TelegramPackPreview _preview({bool isAnimated = false, int count = 2}) =>
    TelegramPackPreview(
      setName: 'H8giop_by_Anwar8bot3',
      title: '24 ملصق - Telegram',
      publisher: 'تيليجرام',
      isAnimated: isAnimated,
      stickerUrls: <String>[
        for (int i = 0; i < count; i++) 'https://example.test/sticker_$i.webp',
      ],
    );

ImportedStickerPack _pack(int count) => ImportedStickerPack(
      packKey: 'key',
      sourceAuthority: 'telegram',
      externalPackId: 'H8giop_by_Anwar8bot3',
      name: '24 ملصق - Telegram',
      publisher: 'تيليجرام',
      trayIconPath: '/tmp/tray.webp',
      imageDataVersion: '1',
      isAnimated: false,
      stickerCount: count,
      installedAtMs: 0,
    );

void main() {
  group('parseTelegramPackLink', () {
    test('لينك كامل', () {
      expect(
        parseTelegramPackLink('https://t.me/addstickers/H8giop_by_Anwar8bot3'),
        'H8giop_by_Anwar8bot3',
      );
    });

    test('بدون scheme وبدومين telegram.me وشرطة في الآخر', () {
      expect(parseTelegramPackLink('  t.me/addstickers/abc_1/  '), 'abc_1');
      expect(parseTelegramPackLink('telegram.me/addstickers/abc'), 'abc');
    });

    test('لينك التطبيق الداخلي tg://', () {
      expect(
        parseTelegramPackLink('tg://addstickers?set=H8giop_by_Anwar8bot3'),
        'H8giop_by_Anwar8bot3',
      );
    });

    test('اسم الحزمة لوحده مقبول', () {
      expect(parseTelegramPackLink('H8giop_by_Anwar8bot3'), 'H8giop_by_Anwar8bot3');
    });

    test('نص مش لينك ولا اسم', () {
      expect(parseTelegramPackLink(''), isNull);
      expect(parseTelegramPackLink('شوف الحزمة دي'), isNull);
      expect(parseTelegramPackLink('https://example.com/addstickers/x'), isNull);
      expect(parseTelegramPackLink('t.me/addstickers/اسم عربي'), isNull);
    });

    test('رابط الحزمة المعروض', () {
      expect(telegramPackUrl('abc'), 'https://t.me/addstickers/abc');
    });
  });

  group('TelegramStickerImporter', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('tg_import_test');
    });

    tearDown(() async {
      if (temp.existsSync()) await temp.delete(recursive: true);
    });

    TelegramStickerImporter build(
      TelegramPackSource source, {
      TelegramPackSaver? save,
      TelegramDownloader? downloader,
    }) =>
        TelegramStickerImporter(
          source: source,
          save: save ??
              ({
                required String authority,
                required String packId,
                required String name,
                required String publisher,
                required List<String> uris,
              }) async =>
                  _pack(uris.length),
          downloader: downloader ??
              (String url) async => Uint8List.fromList(<int>[82, 73, 70, 70]),
          tempDirectory: () async => temp,
        );

    test('لينك صحيح: بينزّل ويحفظ بنفس معرّف الحزمة', () async {
      final source = _FakeSource(_preview());
      String? savedAuthority;
      String? savedPackId;
      String? savedName;
      List<String>? savedUris;

      final importer = build(
        source,
        save: ({
          required String authority,
          required String packId,
          required String name,
          required String publisher,
          required List<String> uris,
        }) async {
          savedAuthority = authority;
          savedPackId = packId;
          savedName = name;
          savedUris = uris;
          return _pack(uris.length);
        },
      );

      final result = await importer.run('https://t.me/addstickers/H8giop_by_Anwar8bot3');

      expect(result.imported, isTrue);
      expect(result.added, 2);
      expect(source.lastName, 'H8giop_by_Anwar8bot3');
      expect(savedAuthority, 'telegram');
      expect(savedPackId, 'H8giop_by_Anwar8bot3');
      expect(savedName, '24 ملصق - Telegram');
      expect(savedUris, hasLength(2));
      expect(savedUris!.every((u) => u.startsWith('file://')), isTrue);
      for (final uri in savedUris!) {
        expect(File(Uri.parse(uri).toFilePath()).existsSync(), isTrue);
      }
    });

    test('لينك غلط: مفيش نداء للمصدر', () async {
      final source = _FakeSource(_preview());
      final result = await build(source).run('كلام عادي');
      expect(result.imported, isFalse);
      expect(result.failure, TelegramImportFailure.badLink);
      expect(source.calls, 0);
    });

    test('حزمة متحركة: بتترفض قبل أي تنزيل', () async {
      final source = _FakeSource(_preview(isAnimated: true));
      var downloads = 0;
      final result = await build(
        source,
        downloader: (String url) async {
          downloads += 1;
          return Uint8List.fromList(<int>[1]);
        },
      ).run('t.me/addstickers/x');
      expect(result.failure, TelegramImportFailure.animated);
      expect(downloads, 0);
    });

    test('كل التنزيلات فشلت: فشل مفهوم مش حزمة فاضية', () async {
      final source = _FakeSource(_preview());
      var saved = 0;
      final result = await build(
        source,
        downloader: (String url) async => throw const SocketException('no net'),
        save: ({
          required String authority,
          required String packId,
          required String name,
          required String publisher,
          required List<String> uris,
        }) async {
          saved += 1;
          return _pack(uris.length);
        },
      ).run('t.me/addstickers/x');
      expect(result.failure, TelegramImportFailure.empty);
      expect(saved, 0);
    });

    test('ملصق تالف بيتخطى والتاني بيتحفظ', () async {
      final source = _FakeSource(_preview());
      var index = 0;
      final result = await build(
        source,
        downloader: (String url) async {
          index += 1;
          if (index == 1) throw const SocketException('bad sticker');
          return Uint8List.fromList(<int>[82, 73, 70, 70]);
        },
      ).run('t.me/addstickers/x');
      expect(result.imported, isTrue);
      expect(result.added, 1);
    });

    test('السيرفر مش متفعّل: الرسالة بتوصل زي ما هي', () async {
      final source = _FakeSource(
        const TelegramImportException(TelegramImportFailure.notAvailable),
      );
      final result = await build(source).run('t.me/addstickers/x');
      expect(result.imported, isFalse);
      expect(result.failure, TelegramImportFailure.notAvailable);
    });
  });
}
