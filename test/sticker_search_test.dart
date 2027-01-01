// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// البحث المحلي في لوحة الملصقات (فريم `g_296` فيه عدسة بحث).

class _Store extends StickerStore {
  _Store(this._packs);
  final List<StickerPack> _packs;
  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
}

StickerPack _pack(String id, String name, List<(String, String)> stickers) =>
    StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[
        for (final s in stickers)
          StickerItem(
            id: s.$1,
            path: 'https://example.invalid/${s.$1}.webp',
            emojis: s.$2,
          ),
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

  Future<void> openPack(WidgetTester tester, String id) async {
    await tester.tap(find.byKey(ValueKey<String>('pack_tab_$id')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> search(WidgetTester tester, String text) async {
    // BUILD-013: صف البحث مش بيتبني قبل ما العدسة تتضغط (`_searchOpen`)،
    // فالتست كان بيدوّر على حقل مش موجود ويفشل على الأساس. بنفتح الأول.
    final Finder field =
        find.byKey(const ValueKey<String>('sticker_search_field'));
    if (field.evaluate().isEmpty) {
      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_search_open')));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
    await tester.enterText(field, text);
    await tester.pump(const Duration(milliseconds: 200));
  }

  testWidgets('عدسة البحث بتفتح حقل، والكتابة بتفلتر بالإيموجي', (tester) async {
    await pump(
      tester,
      _Store(<StickerPack>[
        _pack('pack-a', 'حزمة أ', <(String, String)>[
          ('a1', '😀'),
          ('a2', '🐱'),
        ]),
      ]),
    );
    await openPack(tester, 'pack-a');
    expect(find.byKey(const ValueKey<String>('sticker_tile_a1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('sticker_tile_a2')), findsOneWidget);

    await search(tester, '😀');
    expect(find.byKey(const ValueKey<String>('sticker_tile_a1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('sticker_tile_a2')), findsNothing);
  });

  testWidgets('قفل البحث بيرجّع كل الملصقات', (tester) async {
    await pump(
      tester,
      _Store(<StickerPack>[
        _pack('pack-a', 'حزمة أ', <(String, String)>[
          ('a1', '😀'),
          ('a2', '🐱'),
        ]),
      ]),
    );
    await openPack(tester, 'pack-a');
    await search(tester, '🐱');
    expect(find.byKey(const ValueKey<String>('sticker_tile_a1')), findsNothing);

    await tester.tap(find.byTooltip('قفل البحث'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byKey(const ValueKey<String>('sticker_tile_a1')), findsOneWidget);
  });

  testWidgets('البحث بيطابق اسم الحزمة كمان', (tester) async {
    await pump(
      tester,
      _Store(<StickerPack>[
        _pack('pack-a', 'قطط', <(String, String)>[
          ('a1', '😀'),
          ('a2', '🐱'),
        ]),
      ]),
    );
    await openPack(tester, 'pack-a');
    await search(tester, 'قطط');
    expect(find.byKey(const ValueKey<String>('sticker_tile_a1')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('sticker_tile_a2')), findsOneWidget);
  });
}
