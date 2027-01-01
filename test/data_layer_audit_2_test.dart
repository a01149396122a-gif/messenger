import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:messenger/data/notification_service.dart';
import 'package:messenger/data/notified_log.dart';
import 'package:messenger/data/outbox.dart';
import 'package:messenger/data/status_mute_service.dart';
import 'package:messenger/data/status_mute_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// الجولة التانية من تدقيق طبقة البيانات:
///
/// 1) كتم الحالات: التغيير اللي ما وصلش السيرفر ما يتمسحش بأول قراءة ناجحة.
/// 2) الطابور: حذف عنصر بيتعيد لو الكتابة فشلت، فالعنصر ما يرجعش بعد إعادة
///    التشغيل.
/// 3) الإشعارات: حجز الإشعار بيتفحص تاني بعد الحجز — إشعار رسالة حساب قديم
///    ما يطلعش بعد الخروج.

/// تخزين طابور بيفشل عدد محدد من الكتابات وبعدين ينجح.
class _FlakyStore implements OutboxStore {
  _FlakyStore();

  String? raw;
  int failWrites = 0;

  @override
  Future<String?> read() async => raw;

  @override
  Future<void> write(String data) async {
    if (failWrites > 0) {
      failWrites--;
      throw const FileSystemException('القرص مشغول');
    }
    raw = data;
  }

  @override
  Future<void> clear() async => raw = null;

  @override
  Future<void> quarantine() async => raw = null;
}

/// سيرفر `muted_statuses` وهمي: بيرد على PostgREST بنفس أشكال الردود.
class _MuteServer {
  final List<String> rows = <String>[];
  bool failWrites = false;
  int writes = 0;

  http.Client get client => MockClient((request) async {
        const headers = <String, String>{
          'content-type': 'application/json',
        };
        if (request.method == 'GET') {
          return http.Response(
            jsonEncode(<Map<String, String>>[
              for (final row in rows) <String, String>{'author_id': row},
            ]),
            200,
            headers: headers,
            request: request,
          );
        }
        writes++;
        if (failWrites) {
          return http.Response(
            '{"message":"boom"}',
            500,
            headers: headers,
            request: request,
          );
        }
        if (request.method == 'DELETE') {
          rows.clear();
          return http.Response(
            '[]',
            200,
            headers: headers,
            request: request,
          );
        }
        // upsert: الجسم ممكن يكون صف واحد أو ليستة
        final body = request.body.isEmpty ? null : jsonDecode(request.body);
        final posted = body is List ? body : <Object?>[body];
        for (final row in posted) {
          if (row is! Map) continue;
          final authorId = row['author_id'];
          if (authorId is String && !rows.contains(authorId)) {
            rows.add(authorId);
          }
        }
        return http.Response(
          '[]',
          201,
          headers: headers,
          request: request,
        );
      });
}

/// عميل سوبابيز بجلسة صالحة محليًا (من غير شبكة) وبـHTTP وهمي.
Future<SupabaseClient> _clientFor(_MuteServer server) async {
  final client = SupabaseClient(
    'http://127.0.0.1:1',
    'test-key',
    httpClient: server.client,
  );
  final session = Session(
    accessToken: 'test-token',
    tokenType: 'bearer',
    refreshToken: 'test-refresh',
    expiresIn: 3600,
    user: User(
      id: 'me',
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: DateTime(2026, 1, 1).toIso8601String(),
    ),
  );
  await client.auth.recoverSession(jsonEncode(session.toJson()));
  return client;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await Outbox.instance.useUser(null);
  });

  tearDown(() async {
    Outbox.instance.useStoreForTest(null);
    await Outbox.instance.useUser(null);
  });

  group('كتم الحالات (StatusMuteService)', () {
    test('كتم ما وصلش السيرفر ما يتمسحش بأول قراءة ناجحة', () async {
      final server = _MuteServer();
      final service = StatusMuteService(
        client: await _clientFor(server),
        cache: StatusMuteStore(key: 'status_muted_test'),
      );

      // النت قاطع: الكتم بيتحفظ محليًا والسيرفر بيرفض.
      server.failWrites = true;
      await service.setMuted('author-1', true);
      expect(service.debugPending, {'author-1': true});

      // النت رجع: قراءة ناجحة من السيرفر (اللي لسه ما عندهوش الكتم).
      server.failWrites = false;
      final muted = await service.mutedIds();

      expect(muted, contains('author-1'),
          reason: 'الكتم اللي المستخدم عمله ما يضيعش بمجرد إن القراءة نجحت');
      expect(server.rows, contains('author-1'),
          reason: 'القراءة الناجحة بتعيد إرسال اللي كان معلّق');
      expect(service.debugPending, isEmpty);
    });

    test('الكتم المعلّق بيفضل بعد إعادة فتح الشريط (كاش + قراءة)', () async {
      final server = _MuteServer();
      final cache = StatusMuteStore(key: 'status_muted_test');
      final service = StatusMuteService(
        client: await _clientFor(server),
        cache: cache,
      );

      server.failWrites = true;
      await service.setMuted('author-2', true);

      // نفس التخزين، خدمة جديدة (زي ما الشريط بيتفتح من جديد).
      final again = StatusMuteService(
        client: await _clientFor(server),
        cache: StatusMuteStore(key: 'status_muted_test'),
      );
      server.failWrites = true;
      expect(await again.mutedIds(), contains('author-2'));
    });

    test('فك الكتم المعلّق ما يترجعش من السيرفر', () async {
      final server = _MuteServer()..rows.add('author-3');
      final service = StatusMuteService(
        client: await _clientFor(server),
        cache: StatusMuteStore(key: 'status_muted_test'),
      );

      server.failWrites = true;
      await service.setMuted('author-3', false);
      expect(service.debugPending, {'author-3': false});

      server.failWrites = false;
      final muted = await service.mutedIds();
      expect(muted, isNot(contains('author-3')));
    });

    test('المزامنة العادية لسه شغالة', () async {
      final server = _MuteServer();
      final service = StatusMuteService(
        client: await _clientFor(server),
        cache: StatusMuteStore(key: 'status_muted_test'),
      );

      await service.setMuted('author-4', true);
      expect(service.debugPending, isEmpty);
      expect(server.rows, contains('author-4'));
      expect(await service.mutedIds(), contains('author-4'));
    });
  });

  group('الطابور (Outbox.remove)', () {
    test('حذف عنصر بيتعيد لو الكتابة فشلت مرة', () async {
      final store = _FlakyStore();
      Outbox.instance.useStoreForTest(store);
      await Outbox.instance.enqueue(
        OutboxItem(
          clientMsgId: 'm1',
          chatId: 'chat-1',
          text: 'نص',
          createdAt: DateTime(2026, 12, 23, 9),
        ),
      );
      expect(store.raw, isNotNull);

      // كتابة واحدة تفشل (قرص مشغول لحظة) — من غير إعادة المحاولة، العنصر
      // بيفضل على القرص وبيرجع للطابور مع أول إعادة تشغيل.
      store.failWrites = 1;
      await Outbox.instance.remove('m1');

      expect(jsonDecode(store.raw!) as List<dynamic>, isEmpty,
          reason: 'الملف على القرص لازم يبقى فاضي بعد الحذف');
    });

    test('فشل الكتابة المستمر بيتسجّل مش بيتبلع', () async {
      final store = _FlakyStore();
      Outbox.instance.useStoreForTest(store);
      await Outbox.instance.enqueue(
        OutboxItem(
          clientMsgId: 'm2',
          chatId: 'chat-1',
          text: 'نص',
          createdAt: DateTime(2026, 12, 23, 9),
        ),
      );

      store.failWrites = 5;
      await Outbox.instance.remove('m2');

      expect(Outbox.instance.lastWriteError, isNotNull,
          reason: 'الشات بيقول للمستخدم إن الحذف ما اتحفظش');
    });
  });

  group('الإشعارات (NotificationService)', () {
    test('حجز إشعار لحساب قديم بيترفض والمفاتيح بترجع', () async {
      final service = NotificationService.instance;
      // الحساب اتغيّر بعد ما الطلب بدأ (خرج أو دخل حساب تاني).
      service.debugSetUid('new-user');

      final claimed = await service.claimForUser('old-user', <String>['msg:m1']);

      expect(claimed, isFalse);
      // المفاتيح ما اتحجزش، فمسار FCM (أو الحساب الجديد) يقدر يعرض.
      expect(await NotifiedLog.instance.claimAny(<String>['msg:m1']), isTrue);
    });

    test('حجز إشعار لنفس الحساب لسه شغال', () async {
      final service = NotificationService.instance;
      service.debugSetUid('user-1');

      expect(
        await service.claimForUser('user-1', <String>['msg:m2']),
        isTrue,
      );
      // الرسالة الواحدة إشعار واحد: الحجز التاني بيترفض.
      expect(await NotifiedLog.instance.claimAny(<String>['msg:m2']), isFalse);
    });
  });
}
