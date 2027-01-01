import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:messenger/data/chat_list_cache.dart';
import 'package:messenger/data/local_message_store.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/media_storage.dart';
import 'package:messenger/domain/models/message.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/outbox_flusher.dart';

import 'fake_repository.dart';

/// تخزين في الذاكرة، وبيسجّل كل كتابة (عشان نتأكد إن مفيش كتابة حصلت).
class _Store implements OutboxStore {

  String? raw;
  bool failRead = false;
  final List<String> quarantined = <String>[];
  final List<String> writes = <String>[];
  Completer<void>? writeGate;

  @override
  Future<String?> read() async {
    if (failRead) throw const FileSystemException('الملف مقفول');
    return raw;
  }

  @override
  Future<void> write(String data) async {
    final gate = writeGate;
    if (gate != null) await gate.future;
    raw = data;
    writes.add(data);
  }

  @override
  Future<void> clear() async => raw = null;

  @override
  Future<void> quarantine() async {
    final current = raw;
    if (current != null) quarantined.add(current);
    raw = null;
  }
}

OutboxItem _item(String id, {String? localPath, Map<String, dynamic>? metadata}) =>
    OutboxItem(
      clientMsgId: id,
      chatId: 'chat-1',
      text: 'نص $id',
      createdAt: DateTime(2026, 12, 20, 10, 0),
      type: localPath == null ? 'text' : 'image',
      localPath: localPath,
      metadata: metadata,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Store store;
  late Directory temp;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    store = _Store();
    // الطابور بيفضل مربوط بآخر مستخدم بين الاختبارات: بنفكّه الأول.
    await Outbox.instance.useUser(null);
    Outbox.instance.useStoreForTest(store);
    temp = Directory.systemTemp.createTempSync('outbox_test');
    MediaService.debugUpload = null;
  });

  tearDown(() {
    MediaService.debugUpload = null;
    Outbox.instance.useStoreForTest(null);
    LocalMessageStore.currentUser = null;
    LocalMessageStore.debugPrefs = SharedPreferences.getInstance;
    try {
      temp.deleteSync(recursive: true);
    } catch (_) {
      // مفيش حاجة
    }
  });

  group('العنصر', () {
    test('copyWith بيحافظ على الحقول اللي مش بنغيّرها', () {
      final item = OutboxItem(
        clientMsgId: 'c1',
        chatId: 'chat-1',
        text: 'hi',
        createdAt: DateTime(2026, 12, 20, 10, 0),
        rejections: 2,
        tooLarge: true,
        permanentError: 'سبب',
      );
      final copy = item.copyWith(lostFile: true);
      expect(copy.lostFile, isTrue);
      expect(copy.rejections, 2);
      expect(copy.tooLarge, isTrue);
      expect(copy.permanentError, 'سبب');
      expect(copy.clientMsgId, 'c1');
    });

    test('toJson بيكتب التواريخ UTC وبترجع محلية', () {
      final item = OutboxItem(
        clientMsgId: 'c1',
        chatId: 'chat-1',
        text: 'hi',
        createdAt: DateTime(2026, 7, 1, 12, 0),
        nextAttemptAt: DateTime(2026, 7, 1, 12, 10),
      );
      final json = item.toJson();
      expect(json['created_at'] as String, endsWith('Z'));
      expect(json['next_attempt_at'] as String, endsWith('Z'));

      final back = OutboxItem.fromJson(json)!;
      expect(back.createdAt.isUtc, isFalse);
      expect(back.createdAt.toUtc(), item.createdAt.toUtc());
      expect(back.nextAttemptAt!.toUtc(), item.nextAttemptAt!.toUtc());
    });
  });

  group('الطابور', () {
    test('markLostFile بيحافظ على عدّاد الرفض والعلامات التانية', () async {
      await Outbox.instance.enqueue(
        OutboxItem(
          clientMsgId: 'c1',
          chatId: 'chat-1',
          text: '',
          createdAt: DateTime(2026, 12, 20, 10, 0),
          rejections: 2,
          localPath: '/tmp/x.jpg',
        ),
      );
      await Outbox.instance.markLostFile('c1');
      final stored = (await Outbox.instance.all()).single;
      expect(stored.lostFile, isTrue);
      expect(stored.rejections, 2);
      expect(stored.localPath, '/tmp/x.jpg');
    });

    test('markTooLarge وmarkPermanent بيحافظوا على الرفض والسبب', () async {
      await Outbox.instance.enqueue(
        OutboxItem(
          clientMsgId: 'c2',
          chatId: 'chat-1',
          text: '',
          createdAt: DateTime(2026, 12, 20, 10, 0),
          rejections: 1,
        ),
      );
      await Outbox.instance.markTooLarge('c2');
      var stored = (await Outbox.instance.all()).single;
      expect(stored.tooLarge, isTrue);
      expect(stored.rejections, 1);

      await Outbox.instance.markPermanent('c2', 'مساحة التخزين خلصت');
      stored = (await Outbox.instance.all()).single;
      expect(stored.failed, isTrue);
      expect(stored.permanentError, 'مساحة التخزين خلصت');
      expect(stored.tooLarge, isTrue, reason: 'الحقل ده مش بيتغيّر');
      expect(stored.rejections, 1);
      expect(stored.nextAttemptAt, isNull);
    });

    test('updateMetadata بيحفظ المسار من غير ما يلمس باقي الحقول', () async {
      await Outbox.instance.enqueue(_item('c3'));
      await Outbox.instance.updateMetadata('c3', <String, dynamic>{
        'path': 'chat-1/u/f.jpg',
      });
      final stored = (await Outbox.instance.all()).single;
      expect(stored.metadata?['path'], 'chat-1/u/f.jpg');
      expect(stored.text, 'نص c3');
      expect(stored.createdAt, DateTime(2026, 12, 20, 10, 0));
    });

    test('فشل قراءة عابر مش بيمسح الطابور', () async {
      store
        ..raw = '[{"client_msg_id":"c1","chat_id":"chat-1","text":"hi"}]'
        ..failRead = true;
      await Outbox.instance.load();
      expect(store.quarantined, isEmpty, reason: 'خطأ I/O مش محتوى بايظ');
      expect(await Outbox.instance.count, 0);

      // القراءة رجعت: المحتوى لسه موجود زي ما هو.
      store.failRead = false;
      Outbox.instance.useStoreForTest(store);
      expect(await Outbox.instance.count, 1);
    });

    test('محتوى بايظ بيتنقل جانبًا', () async {
      store.raw = '{ مش JSON';
      await Outbox.instance.load();
      expect(store.quarantined, hasLength(1));
      expect(await Outbox.instance.count, 0);
    });

    test('كتابة معلّقة بعد تغيير المستخدم مش بتتنفّذ', () async {
      await Outbox.instance.enqueue(_item('c1'));
      final before = store.raw;
      store.writeGate = Completer<void>();
      final pending = Outbox.instance.enqueue(_item('c2'));
      // الحساب بيتغير والكتابة لسه مستنية.
      await Outbox.instance.useUser('someone-else');
      store.writeGate!.complete();
      await pending;
      expect(store.raw, before, reason: 'طابور حساب مش بيتكتب في وقت تاني');
      expect(store.writes.where((w) => w.contains('c2')), isEmpty);
    });
  });

  group('التفريغ', () {
    late File file;
    late FakeRepository repo;
    late int uploads;

    setUp(() {
      file = File('${temp.path}/photo.jpg')..writeAsBytesSync(<int>[1, 2, 3]);
      repo = FakeRepository();
      uploads = 0;
      MediaService.debugUpload = ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        uploads++;
        return '$chatId/$uid/uploaded.jpg';
      };
    });

    test('مسار الرفع بيتحفظ قبل الإرسال فالمحاولة الجاية مش بترفع تاني',
        () async {
      repo.sendErrors['نص c1'] = const SocketException('النت قطع');
      await Outbox.instance.enqueue(_item(
        'c1',
        localPath: file.path,
        metadata: <String, dynamic>{'name': 'photo.jpg', 'mime': 'image/jpeg'},
      ));

      await OutboxFlusher.flush(repository: repo, uid: 'u1');
      expect(uploads, 1);
      final stored = (await Outbox.instance.all()).single;
      expect(stored.metadata?['path'], 'chat-1/u1/uploaded.jpg',
          reason: 'المسار لازم يتحفظ قبل sendMessage');

      // المحاولة التانية: الإرسال بينجح من غير رفع تاني.
      await Outbox.instance.makeAllDue();
      await OutboxFlusher.flush(repository: repo, uid: 'u1');
      expect(uploads, 1, reason: 'الملف مرفوع خلاص');
      expect(await Outbox.instance.count, 0);
      expect(file.existsSync(), isFalse, reason: 'اتمسح بعد النجاح');
    });

    test('امتلاء التخزين مش بيمسح النسخة المحلية', () async {
      MediaService.debugUpload = ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        throw const MediaStorageFull();
      };
      await Outbox.instance.enqueue(_item(
        'c2',
        localPath: file.path,
        metadata: <String, dynamic>{'name': 'photo.jpg', 'mime': 'image/jpeg'},
      ));

      await OutboxFlusher.flush(repository: repo, uid: 'u1');

      final stored = (await Outbox.instance.all()).single;
      expect(stored.failed, isTrue);
      expect(stored.permanentError, isNotNull);
      expect(file.existsSync(), isTrue,
          reason: 'بعد ما المساحة تتفضّى نفس الملف هينفع');
    });

    test('رفض الملف نفسه بيمسح الأصل والمصغرة', () async {
      final thumb = File('${temp.path}/thumb.jpg')..writeAsBytesSync(<int>[1]);
      MediaService.debugUpload = ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        throw const MediaUploadRejected('نوع الملف مش مسموح');
      };
      await Outbox.instance.enqueue(_item(
        'c3',
        localPath: file.path,
        metadata: <String, dynamic>{
          'name': 'photo.jpg',
          'mime': 'image/jpeg',
          'thumb_local': thumb.path,
        },
      ));

      await OutboxFlusher.flush(repository: repo, uid: 'u1');

      final stored = (await Outbox.instance.all()).single;
      expect(stored.permanentError, 'نوع الملف مش مسموح');
      expect(file.existsSync(), isFalse);
      expect(thumb.existsSync(), isFalse, reason: 'المصغرة بتتمسح مع الأصل');
    });

    test('تغيير المستخدم في نص التفريغ بيوقف الحلقة', () async {
      final gate = Completer<void>();
      MediaService.debugUpload = ({
        required String chatId,
        required String uid,
        required PickedMedia media,
      }) async {
        await gate.future;
        return 'chat-1/$uid/uploaded.jpg';
      };
      await Outbox.instance.enqueue(_item(
        'c4',
        localPath: file.path,
        metadata: <String, dynamic>{'name': 'photo.jpg', 'mime': 'image/jpeg'},
      ));

      final flushing = OutboxFlusher.flush(repository: repo, uid: 'u1');
      await Future<void>.delayed(Duration.zero);
      await Outbox.instance.useUser('u2');
      gate.complete();
      await flushing;

      expect(repo.calls.where((c) => c.startsWith('sendMessage')), isEmpty,
          reason: 'الرسالة بتاعة u1 ما تتبعتش في جلسة u2');
    });
  });

  group('الكاش المحلي', () {
    test('تغيير المستخدم في نص الحفظ مش بيكتب في مفتاح حد', () async {
      LocalMessageStore.currentUser = 'a';
      LocalMessageStore.debugPrefs = () async {
        final prefs = await SharedPreferences.getInstance();
        // المستخدم بيسجّل خروج والطلب لسه في السكة.
        LocalMessageStore.currentUser = 'b';
        return prefs;
      };

      await LocalMessageStore().save('chat-1', const <ChatMessage>[]);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('msgs_v2_a_chat-1'), isNull);
      expect(prefs.getString('msgs_v2_b_chat-1'), isNull);
    });

    test('كاش القايمة بيتشال عند الخروج', () async {
      final prefs = await SharedPreferences.getInstance();
      await ChatListCache.instance.save('u1', const []);
      await ChatListCache.instance.save('u2', const []);
      expect(prefs.getString('chat_list_cache_v1_u1'), isNotNull);

      await ChatListCache.instance.clear('u1');
      expect(prefs.getString('chat_list_cache_v1_u1'), isNull);
      expect(prefs.getString('chat_list_cache_v1_u2'), isNotNull);

      await ChatListCache.instance.clearAll();
      expect(prefs.getString('chat_list_cache_v1_u2'), isNull);
    });
  });
}
