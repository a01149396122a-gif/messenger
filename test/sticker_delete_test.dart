// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// «إزالة» ملصق من شيت الضغط المطوّل.

class _Store extends StickerStore {
  _Store(this._packs, {this.fail = false});
  List<StickerPack> _packs;
  final bool fail;
  final List<String> deleted = <String>[];

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
  @override
  Future<void> deleteSticker(String stickerId) async {
    deleted.add(stickerId);
    if (fail) throw StateError('rls');
  }
}

StickerPack _pack(String id, String name, int count) => StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[
        for (var i = 0; i < count; i++)
          StickerItem(id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

Future<void> _pump(WidgetTester tester, StickerStore store) async {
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

void main() {
  testWidgets('إزالة ملصق: تأكيد → نداء → اختفاء من الشبكة', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 2)]);
    await _pump(tester, store);
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('إزالة'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sticker-action-delete')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('تشيل الملصق؟'), findsOneWidget);

    await tester.tap(find.text('شيله'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.deleted, <String>['pack-a-0']);
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-a-1')),
        findsOneWidget);
  });

  testWidgets('لو السيرفر رفض، الملصق بيفضل والخطأ بيبان', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 1)], fail: true);
    await _pump(tester, store);
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('sticker-action-delete')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.text('شيله'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.deleted, <String>['pack-a-0']);
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')),
        findsOneWidget);
    expect(find.textContaining('مش قادر أشيل الملصق'), findsOneWidget);
  });
}
