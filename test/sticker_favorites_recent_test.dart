import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// ستور وهمي: بيسجّل كل نداء بيروح للسيرفر من غير أي شبكة.
///
/// قبل التغيير (patch_124 + الدوال دي) الملف ده مش بيتكومپايل أصلاً، لأن
/// [StickerStore] مكانش فيه favoriteStickerIds/toggleFavorite/
/// reorderInstalledPacks.
class _FakeStickerStore implements StickerStore {
  _FakeStickerStore({
    this.packs = const <StickerPack>[],
    List<String> favorites = const <String>[],
  }) : favorites = List<String>.from(favorites);

  final List<StickerPack> packs;
  List<String> favorites;

  /// (الملصق، هل كان في المفضلة قبل الضغط) لكل ضغطة نجمة.
  final List<({String id, bool wasFavorite})> toggles =
      <({String id, bool wasFavorite})>[];

  /// كل نداء ترتيب بترتيب الـids اللي اتبعت.
  final List<List<String>> reorders = <List<String>>[];

  /// الحزم اللي اتحذفت (من زر الحذف اللي جاي من patch_123).
  final List<String> removed = <String>[];

  /// لو true النداء بيرمي، عشان نتأكد إن الواجهة بترجع الحالة القديمة.
  bool failToggle = false;
  bool failReorder = false;

  /// إمكانيات الملصقات: الشيت بيسأل عنها مرة قبل ما يرسم بنود
  /// «إضافة إلى حزمة» و«تعديل». الافتراضي مقفول زي السيرفر قبل الباتش.
  StickerCapabilities caps = StickerCapabilities.none;

  /// (الملصق، الحزمة) لكل نداء إضافة.
  final List<({String stickerId, String packId})> addedToPack =
      <({String stickerId, String packId})>[];

  /// (الملصق، الإيموجي) لكل نداء تعديل.
  final List<({String stickerId, String emojis})> editedEmojis =
      <({String stickerId, String emojis})>[];

  @override
  String? get currentUserId => 'user-1';

  @override
  Future<StickerCapabilities> stickerCapabilities() async => caps;

  @override
  Future<String> addStickerToPack({
    required String stickerId,
    required String packId,
  }) async {
    addedToPack.add((stickerId: stickerId, packId: packId));
    return '$stickerId-$packId';
  }

  @override
  Future<void> updateStickerEmojis({
    required String stickerId,
    required String emojis,
  }) async {
    editedEmojis.add((stickerId: stickerId, emojis: emojis));
  }

  /// (الحزمة، الترتيب) لكل نداء ترتيب ملصقات داخل حزمة.
  final List<({String packId, List<String> order})> packReorders =
      <({String packId, List<String> order})>[];

  @override
  Future<void> reorderPackStickers({
    required String packId,
    required List<String> orderedStickerIds,
  }) async {
    packReorders.add((
      packId: packId,
      order: List<String>.from(orderedStickerIds),
    ));
  }

  @override
  Future<void> setStickerEmojisEverywhere({
    required String stickerId,
    required String emojis,
  }) async {
    editedEmojis.add((stickerId: stickerId, emojis: emojis));
  }

  @override
  Future<List<StickerPack>> installedPacks() async => packs;

  @override
  Future<List<String>> favoriteStickerIds() async => favorites;

  @override
  Future<void> deleteSticker(String stickerId) async {}

  @override
  Future<bool> toggleFavorite(String stickerId,
      {required bool isFavorite}) async {
    toggles.add((id: stickerId, wasFavorite: isFavorite));
    if (failToggle) throw StateError('الشبكة قطعت');
    favorites = isFavorite
        ? <String>[
            for (final id in favorites)
              if (id != stickerId) id
          ]
        : <String>[stickerId, ...favorites];
    return !isFavorite;
  }

  @override
  Future<void> removePack(String packId) async {
    removed.add(packId);
  }

  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {
    reorders.add(List<String>.from(orderedPackIds));
    if (failReorder) throw StateError('الشبكة قطعت');
  }
}

StickerPack _pack(String id, String name, List<String> stickerIds) {
  return StickerPack(
    id: id,
    name: name,
    stickers: <StickerItem>[
      for (final stickerId in stickerIds)
        StickerItem(id: stickerId, path: 'uid/$id/$stickerId.webp'),
    ],
  );
}

Future<void> _pumpSheet(
  WidgetTester tester, {
  required StickerStore store,
  RecentStickersStore? recents,
}) async {
  tester.view.physicalSize = const Size(1200, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: StickerPickerSheet(store: store, recentStore: recents),
      ),
    ),
  );
  // الحزمة المدمجة بتتقرا من AssetManifest — كام إطار لحد ما توصل.
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  group('RecentStickersStore', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('المكرر بيطلع للأول ومش بيتكرر', () async {
      final store = RecentStickersStore();
      await store.record(const StickerItem(id: 's1', path: 'p/s1.webp'));
      await store.record(const StickerItem(id: 's2', path: 'p/s2.webp'));
      await store.record(const StickerItem(id: 's3', path: 'p/s3.webp'));
      final list = await store.record(
        const StickerItem(id: 's1', path: 'p/s1.webp', emojis: '😀'),
      );

      expect(
        list.map((item) => item.id).toList(),
        equals(<String>['s1', 's3', 's2']),
      );
      // المسار والـemoji محفوظين مع الـid، فتاب الأخيرة بيرسم من غير شبكة.
      expect(list.first.path, 'p/s1.webp');
      expect(list.first.emojis, '😀');
    });

    test('السقف ٣٦ ملصق', () async {
      final store = RecentStickersStore();
      for (var i = 0; i < 45; i++) {
        await store.record(StickerItem(id: 's$i', path: 'p/s$i.webp'));
      }
      final list = await store.load();

      expect(list.length, RecentStickersStore.maxItems);
      expect(list.first.id, 's44');
      expect(list.last.id, 's9');
    });

    test('قيمة محلية تالفة بترجع قايمة فاضية مش استثناء', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'recent_stickers_v1': 'مش JSON',
      });
      expect(await RecentStickersStore().load(), isEmpty);
    });
  });

  group('شيت الملصقات', () {
    testWidgets('تابين المفضلة والأخيرة موجودين قبل الحزم', (tester) async {
      await _pumpSheet(tester, store: _FakeStickerStore());

      expect(find.byKey(const ValueKey<String>('sticker_tab_favorites')),
          findsOneWidget);
      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('sticker_tab_recents')),
          findsOneWidget);
    });

    testWidgets('ملصق أخير من حزمة مش محمّلة يفتح شيت الإجراءات',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final recent = RecentStickersStore();
      await recent
          .record(const StickerItem(id: 'remote-1', path: 'u/p/s.webp'));
      await _pumpSheet(tester, store: _FakeStickerStore(), recents: recent);
      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
      await tester.pumpAndSettle();
      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_tab_recents')));
      await tester.pump();
      await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_remote-1')),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('sticker-actions-close')), findsOneWidget);
      expect(find.text('عرض حزمة الملصقات'), findsNothing);
    });

    testWidgets('تاب المفضلة بيعرض الملصقات المفضلة بس', (tester) async {
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1', 's2']),
        ],
        favorites: <String>['s2'],
      );
      await _pumpSheet(tester, store: store);

      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_tab_favorites')));
      await tester.pump();

      // ملصق واحد بس في التاب، وهو المفضل => نجمة مليانة على البلاطة
      // (نجمة الشريط تحت بقت مليانة كمان لأن تاب المفضلة مختار).
      final tileStar = tester.widget<Icon>(find.descendant(
        of: find.byKey(const ValueKey<String>('favorite_star_s2')),
        matching: find.byType(Icon),
      ));
      expect(tileStar.icon, Icons.star);
      expect(
          find.byKey(const ValueKey<String>('favorite_star_s1')), findsNothing);
    });

    testWidgets('النجمة بتضيف الملصق للمفضلة', (tester) async {
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1']),
        ],
      );
      await _pumpSheet(tester, store: store);

      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
      await tester.pump();

      await tester.tap(find.byKey(const ValueKey<String>('favorite_star_s1')));
      await tester.pump();

      expect(store.toggles.length, 1);
      expect(store.toggles.single.id, 's1');
      expect(store.toggles.single.wasFavorite, isFalse);
      // الواجهة بتتحدّث فورًا من غير انتظار رد السيرفر.
      expect(find.byIcon(Icons.star), findsOneWidget);
    });

    testWidgets('لو الشبكة فشلت النجمة بترجع لحالتها', (tester) async {
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1']),
        ],
      )..failToggle = true;
      await _pumpSheet(tester, store: store);

      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('favorite_star_s1')));
      await tester.pump();

      final star = tester.widget<Icon>(find.descendant(
        of: find.byKey(const ValueKey<String>('favorite_star_s1')),
        matching: find.byType(Icon),
      ));
      expect(star.icon, Icons.star_border);
      // النداء راح للسيرفر ورجع فاشل، والواجهة رجّعت النجمة.
      expect(store.toggles.length, 1);
    });

    testWidgets('سهم الترتيب بيبعت ترتيب الحزم للسيرفر', (tester) async {
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1']),
          _pack('pack-b', 'حزمة ب', <String>['s2']),
        ],
      );
      await _pumpSheet(tester, store: store);

      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-b')));
      await tester.pump();

      // الأسهم اتشالت من الشريط؛ الترتيب بقى من شيت الضغط المطوّل.
      await tester
          .longPress(find.byKey(const ValueKey<String>('sticker_tile_s2')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.tap(find.byKey(const Key('sticker-action-move-top')));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(store.reorders.length, 1);
      // الحزمة المدمجة مش في user_sticker_packs فمش بتتبعت.
      expect(store.reorders.single, equals(<String>['pack-b', 'pack-a']));
    });

    testWidgets('الحزمة المدمجة مش بتتحرك بالأسهم', (tester) async {
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1']),
          _pack('pack-b', 'حزمة ب', <String>['s2']),
        ],
      );
      await _pumpSheet(tester, store: store);

      // الحزمة المدمجة مش بتتحذف: ضغط مطوّل على أيقونتها مش بيسأل.
      await tester.longPress(
          find.byKey(ValueKey<String>('pack_tab_${BuiltinStickers.packId}')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('حذف الحزمة؟'), findsNothing);
      expect(store.reorders, isEmpty);
    });

    testWidgets('اختيار ملصق بيرجّعه من غير ما يسجّله في الأخيرة',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final store = _FakeStickerStore(
        packs: <StickerPack>[
          _pack('pack-a', 'حزمة أ', <String>['s1']),
        ],
      );
      StickerItem? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<StickerItem>(
                    context: context,
                    builder: (_) => StickerPickerSheet(store: store),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('افتح'));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey<String>('favorite_star_s1')));
      await tester.pump();
      // الدوس على البلاطة نفسها (مش النجمة) بيرجّع الملصق.
      await tester.tap(find.byKey(const ValueKey<String>('sticker_tile_s1')));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      expect(picked?.id, 's1');
      // العقد الجديد: الاختيار بيرجّع الملصق بس. التسجيل في «الأخيرة» بيحصل
      // بعد إرسال ناجح في شاشة المحادثة (chat_screen)، مش عند الاختيار.
      // الإثبات الموجب والسالب للسلوك ده في p27_sticker_test.
      final recents = await RecentStickersStore().load();
      expect(recents.map((item) => item.id), isNot(contains('s1')));
    });
  });
}
