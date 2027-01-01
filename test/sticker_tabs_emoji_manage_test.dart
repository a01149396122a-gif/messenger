// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/builtin_stickers.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// تابّا «إيموجي» و«إدارة» في لوحة الملصقات (فريم `g_296`).

class _Store extends StickerStore {
  _Store(this._packs);
  List<StickerPack> _packs;
  final List<String> removed = <String>[];
  @override
  Future<List<StickerPack>> installedPacks() async => _packs;
  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
  @override
  Future<void> removePack(String packId) async {
    removed.add(packId);
    _packs = <StickerPack>[
      for (final pack in _packs)
        if (pack.id != packId) pack,
    ];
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

  testWidgets('تاب إدارة بيعرض الحزم وبيحذف اللي من عندنا', (tester) async {
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ', 2),
      _pack('pack-b', 'حزمة ب', 1),
    ]);
    await pump(tester, store);

    // المفتاح اتغيّر: «إدارة» بقى زرار نصي في الهيدر بمفتاح
    // `sticker_panel_manage` (sticker_picker_sheet.dart:838)، والتست كان
    // لسه بيدوّر على `sticker_tab_manage` القديم — يعني العنصر موجود
    // ومفتاحه اتغيّر، مش إنه اتشال.
    await tester.tap(
        find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('إدارة الملصقات'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('manage_pack_pack-a')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('manage_pack_pack-b')),
        findsOneWidget);
    // الحزمة المدمجة بتتعرض بس مش بتتحذف.
    expect(
      find.byKey(ValueKey<String>('manage_pack_${BuiltinStickers.packId}')),
      findsOneWidget,
    );

    await tester.tap(find.descendant(
      of: find.byKey(const ValueKey<String>('manage_pack_pack-a')),
      matching: find.byTooltip('حذف الحزمة'),
    ));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // الحذف بيسأل الأول (نفس تأكيد ضغط الحزمة المطوّل).
    expect(find.text('حذف الحزمة؟'), findsOneWidget);
    await tester.tap(find.text('حذف'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(store.removed, <String>['pack-a']);
  });

  testWidgets('تاب إيموجي بيرجّع الإيموجي المختار للمحادثة', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ', 1)]);
    Object? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  picked = await showModalBottomSheet<Object>(
                    context: context,
                    builder: (_) => StickerPickerSheet(store: store),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    await tester.tap(find.byKey(const ValueKey<String>('sticker_tab_emoji')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    // لوحة الإيموجي بقت جوه الشيت: قسم «الوجوه» و«القلوب» وشريط الأقسام.
    expect(find.byKey(const ValueKey<String>('emoji_panel_list')),
        findsOneWidget);
    expect(find.byKey(const ValueKey<String>('emoji_category_bar')),
        findsOneWidget);
    expect(find.text('الوجوه'), findsOneWidget);
    // شريط الأقسام بيودّي لقسم القلوب، وبعدها نختار قلب.
    await tester.tap(find.byKey(const ValueKey<String>('emoji_cat_القلوب')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('القلوب'), findsOneWidget);
    await tester.tap(find.text('❤️'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(picked, isA<String>());
    expect((picked! as String).isNotEmpty, isTrue);
  });
}
