// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// لوحة الملصقات زي فريم `g_296`: شريط حزم أيقونات تحت، نجمة في الآخر،
/// وشبكة ٤ أعمدة.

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
          StickerItem(id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

void main() {
  Future<void> pump(WidgetTester tester, StickerStore store) async {
    await tester.pumpWidget(
      MaterialApp(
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
    expect(find.byKey(const ValueKey<String>('pack_tab_pack-a')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('pack_tab_pack-b')), findsOneWidget);
    expect(
      find.byKey(ValueKey<String>('pack_tab_${BuiltinStickers.packId}')),
      findsOneWidget,
    );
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
    // ٥ أعمدة مقاسة من لقطة المستخدم (٣٦٠dp: ٥×~٦٤ + ٤×٨ فواصل).
    expect(delegate.crossAxisCount, 5);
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
