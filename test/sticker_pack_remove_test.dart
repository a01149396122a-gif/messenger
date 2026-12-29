// نفس استيراد material المستخدم في باقي الملفات (الترحيل لـmaterial_ui مش
// جزء من الشغل ده)، فبنمنع تكرار نفس الملاحظة هنا.
// ignore_for_file: deprecated_member_use

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// مخزن وهمي: بيسجل نداءات الحذف، وبيرجّع باكتات من غير شبكة.
///
/// `removePack` بيرمي لو `fail` عشان نتأكد إن الشيت مش بيشيل الحزمة من
/// الواجهة قبل ما السيرفر يوافق.
class _FakeStore extends StickerStore {
  _FakeStore(this._packs, {this.fail = false});

  List<StickerPack> _packs;
  final bool fail;
  final List<String> removed = <String>[];

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;

  @override
  Future<void> removePack(String packId) async {
    removed.add(packId);
    if (fail) throw StateError('rpc failed');
    _packs = <StickerPack>[
      for (final pack in _packs)
        if (pack.id != packId) pack,
    ];
  }
}

const String _testUserId = '10000000-0000-4000-8000-000000000001';

/// العقد الجديد في [StickerStore]: «مفيش مستخدم مسجّل» غير «فشل قراءة»،
/// والحزم بترجع فاضية من غير جلسة. فالاختبار بيدخل بحساب زي التطبيق.
Future<void> _signIn(SupabaseClient client) async {
  final Session session = Session(
    accessToken: 'token-$_testUserId',
    tokenType: 'bearer',
    refreshToken: 'refresh-$_testUserId',
    expiresIn: 3600,
    user: User(
      id: _testUserId,
      appMetadata: const <String, dynamic>{},
      userMetadata: const <String, dynamic>{},
      aud: 'authenticated',
      createdAt: DateTime.utc(2026).toIso8601String(),
    ),
  );
  await client.auth.recoverSession(jsonEncode(session.toJson()));
}

/// باكت سيرفر من غير ملصقات: الشبكة الفاضية بتخلي الاختبار ما يستناش
/// تحميل صورة من الشبكة، وpumpAndSettle بيرجع على طول.
StickerPack _pack(String id, String name) => StickerPack(id: id, name: name);

Future<void> _pumpSheet(WidgetTester tester, StickerStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: StickerPickerSheet(store: store)),
    ),
  );
  // الحزمة المدمجة بتتقرا من الأصول، وباكتات السيرفر من المخزن.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Finder _packFinder(String packId) =>
    find.byKey(ValueKey<String>('pack_tab_$packId'));

/// الحزمة بقت أيقونة في شريط تحت (فريم `g_296`) مش شيب، فالحالة
/// المختارة بتتقري من الإطار الأخضر حوالين الأيقونة.
bool _packSelected(WidgetTester tester, String packId) {
  final box = tester.widget<Container>(
    find.byKey(ValueKey<String>('pack_tab_$packId')),
  );
  final decoration = box.decoration! as BoxDecoration;
  return decoration.border != null;
}

void main() {
  group('حذف حزمة من شيت الملصقات', () {
    testWidgets('الضغط المطوّل بيسأل، والحذف بينادي RPC وبيشيل الحزمة',
        (tester) async {
      final store = _FakeStore(<StickerPack>[
        _pack('pack-a', 'حزمة أ'),
        _pack('pack-b', 'حزمة ب'),
      ]);
      await _pumpSheet(tester, store);

      expect(_packFinder('pack-a'), findsOneWidget);
      await tester.longPress(_packFinder('pack-a'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('حذف الحزمة؟'), findsOneWidget);

      await tester.tap(find.text('حذف'));
      // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(store.removed, <String>['pack-a']);
      expect(_packFinder('pack-a'), findsNothing);
      expect(_packFinder('pack-b'), findsOneWidget);
    });

    testWidgets('إلغاء التأكيد ما بيعملش أي نداء', (tester) async {
      final store = _FakeStore(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
      await _pumpSheet(tester, store);

      await tester.longPress(_packFinder('pack-a'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('إلغاء'));
      // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(store.removed, isEmpty);
      expect(_packFinder('pack-a'), findsOneWidget);
    });

    testWidgets('حذف آخر حزمة بيرجّع التاب لأول حزمة من غير RangeError',
        (tester) async {
      final store = _FakeStore(<StickerPack>[
        _pack('pack-a', 'حزمة أ'),
        _pack('pack-b', 'حزمة ب'),
      ]);
      await _pumpSheet(tester, store);

      // آخر تاب هو «حزمة ب» — ده اللي بيكسر الفهرس لو اتشال.
      await tester.tap(_packFinder('pack-b'));
      // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(_packSelected(tester, 'pack-b'), isTrue);

      await tester.longPress(_packFinder('pack-b'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('حذف'));
      // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(tester.takeException(), isNull);
      expect(_packFinder('pack-b'), findsNothing);
      // أول حزمة في القايمة هي المدمجة (Fluent).
      expect(_packSelected(tester, BuiltinStickers.packId), isTrue);
      expect(find.byType(GridView), findsOneWidget);
    });

    testWidgets('فشل الـRPC بيسيب الحزمة وبيعرض خطأ', (tester) async {
      final store =
          _FakeStore(<StickerPack>[_pack('pack-a', 'حزمة أ')], fail: true);
      await _pumpSheet(tester, store);

      await tester.longPress(_packFinder('pack-a'));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.text('حذف'));
      // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(store.removed, <String>['pack-a']);
      expect(_packFinder('pack-a'), findsOneWidget);
      expect(find.textContaining('مش قادرين نحذف الحزمة'), findsOneWidget);
    });

    testWidgets('لمس الحزمة المدمجة يشرح إنها جزء من التطبيق بدون حذف',
        (tester) async {
      final store = _FakeStore(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
      await _pumpSheet(tester, store);

      await tester.longPress(
          find.byKey(ValueKey<String>('pack_tab_${BuiltinStickers.packId}')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.text('الحزمة مدمجة'), findsOneWidget);
      expect(find.text('الحزمة دي موجودة جوه التطبيق ومش بتتحذف.'),
          findsOneWidget);
      expect(find.text('تمام'), findsOneWidget);
      await tester.tap(find.text('تمام'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(store.removed, isEmpty);
      expect(_packFinder(BuiltinStickers.packId), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('اسم حزمة طويل بيتقصّ جوّه التاب على 320 من غير overflow',
        (tester) async {
      // ٦٠ حرف مسموحين في اسم الحزمة، فالشريط مش مسموح يطلع بره الشاشة.
      // الاسم بقى في tooltip الأيقونة (فريم g_296: أيقونات مش شيباب).
      const longName =
          'ملصقاتي المفضلة جدًا واللي بحبها أكتر من أي حاجة تانية خالص';
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final store = _FakeStore(<StickerPack>[_pack('pack-a', longName)]);
      await _pumpSheet(tester, store);

      // أي RenderFlex overflow بيطلع كاستثناء في الاختبار.
      expect(tester.takeException(), isNull);
      final tip = tester.widget<Tooltip>(
        find.ancestor(
          of: find.byKey(const ValueKey<String>('pack_tab_pack-a')),
          matching: find.byType(Tooltip),
        ),
      );
      expect(tip.message, longName);
      // أقصى عرض للشيب نص الشاشة + هامش الشيب (Spacing.xs من الناحيتين
      // وpadding الشيب الداخلي).
      final iconWidth = tester
          .getSize(find.byKey(const ValueKey<String>('pack_tab_pack-a')))
          .width;
      expect(iconWidth, lessThanOrEqualTo(56));
    });
  });

  group('StickerStore على السيرفر', () {
    late HttpServer server;
    late SupabaseClient client;
    late List<Uri> requests;
    late List<String> methods;
    late List<String> bodies;
    HttpOverrides? savedOverrides;

    setUp(() async {
      // فلتر flutter_test بيرد على أي طلب HTTP، والاختبار ده بيفتح سيرفر
      // محلي وبيتكلم معاه فعلاً.
      savedOverrides = HttpOverrides.current;
      HttpOverrides.global = null;
      requests = <Uri>[];
      methods = <String>[];
      bodies = <String>[];
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      client = SupabaseClient('http://127.0.0.1:${server.port}', 'test-key');
      await _signIn(client);
      server.listen((request) async {
        final body = await utf8.decoder.bind(request).join();
        requests.add(request.uri);
        methods.add(request.method);
        bodies.add(body);
        final response = request.response;
        response.headers.contentType = ContentType.json;
        switch (request.uri.path) {
          case '/rest/v1/user_sticker_packs':
            response.write(jsonEncode(<Object>[
              <String, Object?>{'pack_id': 'p1'},
              <String, Object?>{'pack_id': 'p2'},
            ]));
          case '/rest/v1/sticker_packs':
            // السيرفر بيرجّع الحيّ والمحذوف الاتنين (كإن الفلتر ما اتطبّقش):
            // الحزام في الكلاينت لازم يشيل المحذوف.
            response.write(jsonEncode(<Object>[
              <String, Object?>{
                'id': 'p1',
                'name': 'حزمة واحد',
                'tray_path': null,
                'deleted_at': null,
              },
              <String, Object?>{
                'id': 'p2',
                'name': 'حزمة محذوفة',
                'tray_path': null,
                'deleted_at': '2026-12-23T00:00:00+00:00',
              },
            ]));
          case '/rest/v1/stickers':
            response.write(jsonEncode(<Object>[
              <String, Object?>{
                'id': 's1',
                'pack_id': 'p1',
                'path': 'uid/p1/a.webp',
                'emojis': '',
                'position': 0,
              },
            ]));
          case '/rest/v1/rpc/remove_user_sticker_pack':
            // دالة void: PostgREST بيرجّع null.
            response.write('null');
          default:
            response.statusCode = 404;
            response
                .write(jsonEncode(<String, Object>{'message': 'not found'}));
        }
        await response.close();
      });
    });

    tearDown(() async {
      await server.close(force: true);
      HttpOverrides.global = savedOverrides;
    });

    test('قراءة الحزم بتستثني deleted_at وبتتجاهل المحذوف', () async {
      final store = StickerStore(client: client);
      final packs = await store.installedPacks();

      // ١) اللي أنا مركّبه، ٢) الحزم من غير المحذوف، ٣) الملصقات.
      expect(
        requests.map((r) => r.path),
        <String>[
          '/rest/v1/user_sticker_packs',
          '/rest/v1/sticker_packs',
          '/rest/v1/stickers',
        ],
      );

      final packsQuery = requests[1];
      expect(
        packsQuery.queryParameters['deleted_at'],
        'is.null',
        reason: 'الفلتر لازم يكون على الاستعلام نفسه',
      );
      final idFilter = packsQuery.queryParameters['id'] ?? '';
      expect(idFilter, contains('p1'));
      expect(idFilter, contains('p2'));

      // المحذوف (p2) اترمى، والباقي p1 بملصقه.
      expect(packs.map((p) => p.id), <String>['p1']);
      expect(packs.single.stickers.single.id, 's1');
    });

    test('الحذف بينادي remove_user_sticker_pack بالمعامل p_pack', () async {
      final store = StickerStore(client: client);
      await store.removePack('p1');

      expect(requests.single.path, '/rest/v1/rpc/remove_user_sticker_pack');
      expect(methods.single, 'POST');
      expect(
        jsonDecode(bodies.single),
        <String, Object?>{'p_pack': 'p1'},
      );
    });
  });
}
