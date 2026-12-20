import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/upload_session_store.dart';

void main() {
  late Directory dir;
  late UploadSessionStore store;
  late File media;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('upload-session-');
    store = UploadSessionStore(directory: () async => dir);
    media = File('${dir.path}/clip.mp4')..writeAsBytesSync(<int>[1, 2, 3]);
  });

  tearDown(() async {
    await dir.delete(recursive: true);
  });

  UploadSession session({String chatId = 'chat1', DateTime? savedAt}) =>
      UploadSession(
        chatId: chatId,
        uid: 'u1',
        path: media.path,
        name: 'clip.mp4',
        mime: 'video/mp4',
        size: 3,
        isImage: false,
        caption: 'شوف ده',
        savedAt: savedAt ?? DateTime.now(),
      );

  test('الجلسة بتتحفظ في ملف JSON وبتترجع زي ما هي', () async {
    await store.save(session());
    final file = File('${dir.path}/upload_sessions.json');
    expect(file.existsSync(), isTrue);
    final decoded = jsonDecode(file.readAsStringSync()) as Map;
    expect(decoded.keys, <String>['chat1']);

    final pending = await store.pending('chat1');
    expect(pending, isNotNull);
    expect(pending!.name, 'clip.mp4');
    expect(pending.size, 3);
    expect(pending.caption, 'شوف ده');
    expect(pending.mime, 'video/mp4');
  });

  test('جلسة عدّى عليها 24 ساعة بتتشال ومش بترجع', () async {
    await store.save(
      session(savedAt: DateTime.now().subtract(const Duration(hours: 25))),
    );
    expect(await store.pending('chat1'), isNull);
    final data = jsonDecode(
      File('${dir.path}/upload_sessions.json').readAsStringSync(),
    ) as Map;
    expect(data, isEmpty);
  });

  test('لو الملف نفسه اتشال، الجلسة بتتشال', () async {
    await store.save(session());
    media.deleteSync();
    expect(await store.pending('chat1'), isNull);
  });

  test('clear بتمسح المحادثة وبسايب التانية', () async {
    await store.save(session());
    await store.save(session(chatId: 'chat2'));
    await store.clear('chat1');
    expect(await store.pending('chat1'), isNull);
    expect(await store.pending('chat2'), isNotNull);
  });

  test('ملف تالف ما بيكسرش الشاشة', () async {
    File('${dir.path}/upload_sessions.json').writeAsStringSync('{oops');
    expect(await store.pending('chat1'), isNull);
    await store.save(session());
    expect(await store.pending('chat1'), isNotNull);
  });
}
