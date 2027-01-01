import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/incoming_intent.dart';

/// اللي بييجي من أندرويد لما حد يشارك من تطبيق تاني أو يفتح لينك محادثة.
void main() {
  group('قراءة الطلب الجاي من أندرويد', () {
    test('مشاركة نص', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'text': 'شوف اللينك ده https://example.com',
      });
      expect(intent, isNotNull);
      expect(intent!.kind, IncomingIntent.shareKind);
      expect(intent.text, 'شوف اللينك ده https://example.com');
      expect(intent.path, isNull);
    });

    test('مشاركة ملف', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'path': '/data/cache/shared_in/photo.jpg',
        'name': 'photo.jpg',
        'mime': 'image/jpeg',
      });
      expect(intent!.path, '/data/cache/shared_in/photo.jpg');
      expect(intent.name, 'photo.jpg');
      expect(intent.mime, 'image/jpeg');
    });

    test('لينك محادثة', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'link',
        'url': 'messenger://chat/c-123',
      });
      expect(intent!.kind, IncomingIntent.linkKind);
      expect(intent.chatId, 'c-123');
    });

    test('خطأ بيوصل زي ما هو', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'error': 'too_large',
      });
      expect(intent!.error, 'too_large');
    });

    test('نوع مش معروف أو مش خريطة = مفيش حاجة', () {
      expect(IncomingIntent.fromMap(<String, Object?>{'kind': 'other'}), isNull);
      expect(IncomingIntent.fromMap(null), isNull);
      expect(IncomingIntent.fromMap('نص'), isNull);
      expect(IncomingIntent.fromMap(<String, Object?>{}), isNull);
    });

    test('حقول فاضية بتبقى null مش نص فاضي', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'text': '   ',
        'path': '',
      });
      expect(intent!.text, isNull);
      expect(intent.path, isNull);
    });
  });

  group('استخراج المحادثة من اللينك', () {
    IncomingIntent link(String url) =>
        IncomingIntent(kind: IncomingIntent.linkKind, url: url);

    test('messenger://chat/<id>', () {
      expect(link('messenger://chat/abc').chatId, 'abc');
    });

    test('messenger:///chat/<id>', () {
      expect(link('messenger:///chat/abc').chatId, 'abc');
    });

    test('سكيم تاني = null', () {
      expect(link('https://example.com/chat/abc').chatId, isNull);
    });

    test('لينك من غير محادثة = null', () {
      expect(link('messenger://chat').chatId, isNull);
      expect(link('messenger://').chatId, isNull);
      expect(link('messenger://profile/abc').chatId, isNull);
    });

    test('من غير لينك = null', () {
      expect(
        const IncomingIntent(kind: IncomingIntent.shareKind, text: 'x').chatId,
        isNull,
      );
    });
  });

  group('الملف المرفق كميديا للإرسال', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('incoming_share');
    });

    test('ملف موجود بيتحوّل لميديا بنوعه', () async {
      final file = File('${dir.path}/clip.mp4')..writeAsBytesSync(<int>[0, 1, 2]);
      final intent = IncomingIntent(
        kind: IncomingIntent.shareKind,
        path: file.path,
        name: 'clip.mp4',
        mime: 'video/mp4',
      );
      final media = intent.asPickedMedia();
      expect(media, isNotNull);
      expect(media!.name, 'clip.mp4');
      expect(media.mime, 'video/mp4');
      expect(media.size, 3);
      expect(media.isVideo, isTrue);
      expect(media.isImage, isFalse);
    });

    test('صورة بتتعرف كصورة', () async {
      final file = File('${dir.path}/p.png')..writeAsBytesSync(<int>[0]);
      final intent = IncomingIntent(
        kind: IncomingIntent.shareKind,
        path: file.path,
        mime: 'image/png',
      );
      final media = intent.asPickedMedia();
      expect(media!.isImage, isTrue);
      expect(media.name, 'p.png');
    });

    test('ملف مش موجود أو من غير مسار = null', () async {
      expect(
        IncomingIntent(
          kind: IncomingIntent.shareKind,
          path: '${dir.path}/missing.jpg',
          mime: 'image/jpeg',
        ).asPickedMedia(),
        isNull,
      );
      expect(
        const IncomingIntent(kind: IncomingIntent.shareKind, text: 'x')
            .asPickedMedia(),
        isNull,
      );
    });
  });

  group('مشاركة أكتر من ملف مرة واحدة', () {
    test('المسارات والأسماء بتوصل', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'paths': <String>['/a/1.jpg', '/a/2.jpg'],
        'names': <String>['1.jpg', '2.jpg'],
        'mime': 'image/jpeg',
        'partial': true,
      });
      expect(intent!.paths, <String>['/a/1.jpg', '/a/2.jpg']);
      expect(intent.names, <String>['1.jpg', '2.jpg']);
      expect(intent.partial, isTrue);
    });

    test('قايمة المسارات الفاضية مش بتكسر', () {
      final intent = IncomingIntent.fromMap(<String, Object?>{
        'kind': 'share',
        'paths': <Object?>[],
      });
      expect(intent!.paths, isEmpty);
      expect(intent.asPickedMediaList(), isEmpty);
    });

    test('كل ملف موجود بيتحوّل لميديا، والناقص بيتخطّى', () async {
      final dir = await Directory.systemTemp.createTemp('incoming_multi');
      final one = File('${dir.path}/1.jpg')..writeAsBytesSync(<int>[1, 2]);
      final two = File('${dir.path}/2.jpg')..writeAsBytesSync(<int>[3]);
      final intent = IncomingIntent(
        kind: IncomingIntent.shareKind,
        paths: <String>[one.path, '${dir.path}/missing.jpg', two.path],
        names: <String>['1.jpg', 'اتشال.jpg', '2.jpg'],
        mime: 'image/jpeg',
      );
      final media = intent.asPickedMediaList();
      expect(media.length, 2);
      expect(media.first.name, '1.jpg');
      expect(media.first.isImage, isTrue);
      expect(media.last.size, 1);
    });
  });
}
