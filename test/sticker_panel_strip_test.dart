// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// لوحة الملصقات زي فريم `g_296`: شريط حزم أيقونات تحت، شبكة ٥ أعمدة، نجمة في الآخر.

class _Store extends StickerStore {
  _Store(this._packs);
  final List<StickerPack> _packs;
  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
}

StickerPack _pack(String id, String name, int count) => StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[
        for (var i = 0; i < count; i++)
          StickerItem(
              id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

void main() {
  Future<void> pump(WidgetTester tester, StickerStore store) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: StickerPickerSheet(store: store)),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('شريط الحزم تحت شبكة الملصقات، ومفيهوش شيباب', (tester) async {
    await pump(
      tester,
      _Store(<StickerPack>[
        _pack('pack-a', 'حزمة أ', 2),
        _pack('pack-b', 'حزمة ب', 2),
      ]),
    );

    // مفيش ChoiceChip في اللوحة خلاص.
    expect(find.byType(ChoiceChip), findsNothing);

    final strip = find.byKey(const ValueKey<String>('sticker_tab_favorites'));
    final grid = find.byType(GridView);
    expect(strip, findsOneWidget);
    expect(grid, findsOneWidget);
    // الشريط تحت الشبكة (y أكبر).
    expect(tester.getCenter(strip).dy, greaterThan(tester.getCenter(grid).dy));

    // أيقونة كل حزمة موجودة.
    expect(
        find.byKey(const ValueKey<String>('pack_tab_pack-a')), findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('pack_tab_pack-b')), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('pack_tab_${BuiltinStickers.packId}')),
      findsOneWidget,
    );
  });

  testWidgets('ثلاثة صفوف كاملة تظل ظاهرة على 320 و360 و412dp', (tester) async {
    addTearDown(tester.view.reset);
    const sizes = <(double, double)>[
      (320, 568),
      (360, 640),
      (412, 915),
    ];
    const expectedHeights = <double>[296.4, 320.4, 351.6];
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 24)]);

    for (var i = 0; i < sizes.length; i++) {
      final (width, height) = sizes[i];
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      await pump(tester, store);
      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      final panel = find.byKey(const ValueKey<String>('sticker_panel'));
      expect(tester.getSize(panel).height, closeTo(expectedHeights[i], 0.1));
      final tabs = tester.getRect(
        find.byKey(const ValueKey<String>('sticker_tabs_bar')),
      );
      final firstCells = <Rect>[
        for (final index in <int>[0, 4, 9])
          tester.getRect(
            find.byKey(ValueKey<String>('sticker_tile_pack-a-$index')),
          ),
      ];
      expect(firstCells, hasLength(3));
      for (final rect in firstCells) {
        expect(rect.bottom, lessThanOrEqualTo(tabs.top + 0.1));
      }
      expect(firstCells[1].top - firstCells[0].top,
          closeTo(StickerPanelMetrics.gridCellSide(width) + 7, 0.1));
      expect(firstCells[2].top - firstCells[1].top,
          closeTo(StickerPanelMetrics.gridCellSide(width) + 7, 0.1));

      await tester.drag(
        find.byKey(const ValueKey<String>('sticker_grid')),
        const Offset(0, -200),
      );
      for (var frame = 0; frame < 6; frame++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        tester
            .getRect(
              find.byKey(const ValueKey<String>('sticker_tile_pack-a-20')),
            )
            .top,
        lessThan(tabs.top),
        reason: '$width×$height: الشبكة تفضل قابلة للتمرير بعد الصف الثالث',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('الشبكة ٥ أعمدة', (tester) async {
    tester.view.physicalSize = const Size(412, 892);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pump(tester, _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 8)]));
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final grid = tester.widget<GridView>(find.byType(GridView));
    final delegate =
        grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    // خمسة أعمدة في كل عرض اختبار، وحجم الخلية محسوب من مصدر واحد.
    expect(delegate.crossAxisCount, 5);
  });

  testWidgets('٨ حزم ظاهرة بأهداف ٣٥×٤٨dp غير متداخلة عند 360dp',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await pump(
      tester,
      _Store(<StickerPack>[
        for (var i = 0; i < 8; i++) _pack('pack-$i', 'حزمة $i', 1),
      ]),
    );

    final packRects = <Rect>[
      for (var i = 0; i < 8; i++)
        tester.getRect(
          find.byKey(ValueKey<String>('pack_touch_target_pack-$i')),
        ),
    ];
    for (final rect in packRects) {
      expect(rect.width, closeTo(35, 0.1));
      expect(rect.height, closeTo(48, 0.1));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(360));
    }
    packRects.sort((a, b) => a.left.compareTo(b.left));
    for (var i = 1; i < packRects.length; i++) {
      expect(packRects[i - 1].right, lessThanOrEqualTo(packRects[i].left));
    }
  });

  testWidgets('قياس الخلايا ٥ أعمدة عند 320 و360 و412dp', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 4)]);
    addTearDown(tester.view.reset);
    for (final width in <double>[320, 360, 412]) {
      tester.view.physicalSize = Size(width, 640);
      tester.view.devicePixelRatio = 1.0;
      await pump(tester, store);
      await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      final double expectedCell = (width - 8 - 28) / 5;
      final Rect create = tester.getRect(
        find.byKey(const ValueKey<String>('sticker_create_tile')),
      );
      expect(create.width, closeTo(52.7, 0.1));
      expect(create.height, closeTo(52.7, 0.1));
      for (var index = 0; index < 4; index++) {
        final Rect tile = tester.getRect(
          find.byKey(ValueKey<String>('sticker_tile_pack-a-$index')),
        );
        expect(tile.width, closeTo(expectedCell, 0.1), reason: '$width dp');
        expect(tile.height, closeTo(expectedCell, 0.1), reason: '$width dp');
      }
      final Rect first = tester.getRect(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')),
      );
      final Rect second = tester.getRect(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-1')),
      );
      expect(first.left - second.right, closeTo(7, 0.1));
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('فتح اللوحة يقفل الكيبورد والبحث يصغّر الشبكة القابلة للتمرير',
      (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    addTearDown(tester.view.reset);
    final composerFocus = FocusNode();
    addTearDown(composerFocus.dispose);
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 24)]);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(
        body: Column(
          children: <Widget>[
            TextField(
              key: const ValueKey<String>('composer_field'),
              focusNode: composerFocus,
            ),
            const Spacer(),
            Builder(
              builder: (context) => TextButton(
                key: const ValueKey<String>('open_sticker_sheet'),
                onPressed: () {
                  showAppSheet<void>(
                    context: context,
                    scrollBody: false,
                    builder: (_) => StickerPickerSheet(store: store),
                  );
                },
                child: const Text('ملصقات'),
              ),
            ),
          ],
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey<String>('composer_field')));
    await tester.pump();
    expect(composerFocus.hasFocus, isTrue);

    await tester.tap(find.byKey(const ValueKey<String>('open_sticker_sheet')));
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(composerFocus.hasFocus, isFalse);
    expect(find.byKey(const ValueKey<String>('sticker_panel')), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding();
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('sticker_panel')))
          .height,
      closeTo(296.4, 0.1),
    );

    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey<String>('sticker_search_open')));
    for (var frame = 0; frame < 4; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    for (var frame = 0; frame < 8; frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(
      tester
          .getSize(find.byKey(const ValueKey<String>('sticker_panel')))
          .height,
      lessThan(296.4),
    );

    final grid = find.byKey(const ValueKey<String>('sticker_grid'));
    final scrollable = find.descendant(
      of: grid,
      matching: find.byType(Scrollable),
    );
    final ScrollableState state = tester.state<ScrollableState>(scrollable);
    expect(state.position.maxScrollExtent, greaterThan(0));
    await tester.drag(grid, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 100));
    expect(state.position.pixels, greaterThan(0));
  });

  testWidgets('النجمة أول الشريط والإضافة آخره', (tester) async {
    await pump(tester, _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 2)]));

    final fav = tester
        .getCenter(find.byKey(const ValueKey<String>('sticker_tab_favorites')))
        .dx;
    final pack = tester
        .getCenter(find.byKey(const ValueKey<String>('pack_tab_pack-a')))
        .dx;
    final add = tester
        .getCenter(find.byKey(const ValueKey<String>('sticker_tab_add')))
        .dx;
    // ترتيب اللقطة: النجمة أول الشريط (أقصى اليمين في RTL)، الحزم في
    // النص، وزرار الإضافة آخر الشريط على الشمال.
    expect(fav, greaterThan(pack));
    expect(add, lessThan(pack));

    // كبسولة الوضع فوق الشبكة، والإيموجي جزء منها مش أيقونة في الشريط.
    final pill = find.byKey(const ValueKey<String>('sticker_mode_pill'));
    expect(pill, findsOneWidget);
    expect(
      tester.getCenter(pill).dy,
      lessThan(tester
          .getCenter(find.byKey(const ValueKey<String>('sticker_tabs_bar')))
          .dy),
    );
  });
}
