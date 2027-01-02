// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// «إضافة إلى حزمة الملصقات» و«تعديل» (patch_140).
///
/// القاعدة اللي التستات دي بتحرسها: البند بيظهر بس لما السيرفر عنده الدالة
/// والصلاحية. الباتش مش مطبَّق = البند مش موجود خالص، مفيش بند بيفشل.

class _Store extends StickerStore {
  _Store(
    this._packs, {
    this.caps = const StickerCapabilities(addToPack: true, editSticker: true),
    this.refuseAdd = false,
  });

  final List<StickerPack> _packs;
  final StickerCapabilities caps;
  final bool refuseAdd;

  final List<String> added = <String>[];
  final List<String> edits = <String>[];
  final List<String> reorders = <String>[];
  final List<String> editsEverywhere = <String>[];
  final List<String> deleted = <String>[];

  @override
  String? get currentUserId => 'me';

  @override
  Future<StickerCapabilities> stickerCapabilities() async => caps;

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<String> addStickerToPack({
    required String stickerId,
    required String packId,
  }) async {
    added.add('$stickerId->$packId');
    if (refuseAdd) throw StateError('42501');
    return 'copy-$stickerId';
  }

  @override
  Future<void> updateStickerEmojis({
    required String stickerId,
    required String emojis,
  }) async {
    edits.add('$stickerId:$emojis');
  }

  @override
  Future<void> reorderPackStickers({
    required String packId,
    required List<String> orderedStickerIds,
  }) async {
    reorders.add('$packId:${orderedStickerIds.join(",")}');
  }

  @override
  Future<void> setStickerEmojisEverywhere({
    required String stickerId,
    required String emojis,
  }) async {
    editsEverywhere.add('$stickerId:$emojis');
  }

  @override
  Future<void> deleteSticker(String stickerId) async {
    deleted.add(stickerId);
  }
}

StickerPack _pack(
  String id,
  String name, {
  String? ownerId = 'me',
  int count = 2,
}) =>
    StickerPack(
      id: id,
      name: name,
      ownerId: ownerId,
      stickers: <StickerItem>[
        for (var i = 0; i < count; i++)
          StickerItem(
              id: '$id-$i', path: 'https://example.invalid/$id-$i.webp'),
      ],
    );

Future<void> _pump(WidgetTester tester, StickerStore store) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        // مفتاح جديد كل مرة: من غيره pumpWidget تانية بتعيد استخدام نفس
        // الـState، فالإمكانيات القديمة بتفضل متخزنة.
        child:
            Scaffold(body: StickerPickerSheet(key: UniqueKey(), store: store)),
      ),
    ),
  );
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _openPackTab(WidgetTester tester, String packId) async {
  await tester.tap(find.byKey(ValueKey<String>('pack_tab_$packId')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _longPressSticker(WidgetTester tester, String stickerId) async {
  await tester
      .longPress(find.byKey(ValueKey<String>('sticker_tile_$stickerId')));
  // صور الشبكة مش بتخلص تحميل، فبنعدّد pumps بدل pumpAndSettle.
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('الباتش مطبَّق: البندين بيظهروا في شيت الضغط المطوّل',
      (tester) async {
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ'),
      _pack('pack-b', 'حزمة ب'),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    expect(find.text('إضافة إلى حزمة الملصقات'), findsOneWidget);
    expect(find.text('تعديل'), findsOneWidget);
  });

  testWidgets('الباتش مش مطبَّق: البندين مش موجودين خالص', (tester) async {
    final store = _Store(
      <StickerPack>[_pack('pack-a', 'حزمة أ'), _pack('pack-b', 'حزمة ب')],
      caps: StickerCapabilities.none,
    );
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    expect(find.text('إضافة إلى حزمة الملصقات'), findsNothing);
    expect(find.text('تعديل'), findsNothing);
    expect(find.byKey(const Key('sticker-action-add-to-pack')), findsNothing);
    expect(find.byKey(const Key('sticker-action-edit')), findsNothing);
    // الشيت نفسه شغال: الصفوف اللي مالهاش علاقة بالباتش زي ما هي.
    expect(find.text('عرض حزمة الملصقات'), findsOneWidget);
    expect(find.text('إزالة'), findsOneWidget);
  });

  testWidgets('إضافة ملصق لحزمة تانية: بيظهر فيها بنفس المسار', (tester) async {
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ'),
      _pack('pack-b', 'حزمة ب'),
      _pack('pack-c', 'حزمة حد تاني', ownerId: 'other'),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    await tester.tap(find.byKey(const Key('sticker-action-add-to-pack')));
    await _settle(tester);

    // شيت اختيار الحزمة: حزمتي أنا بس، والحزمة اللي فيها الملصق مش معروضة.
    expect(find.text('ضيف الملصق لحزمة'), findsOneWidget);
    expect(find.byKey(const Key('sticker-target-pack-b')), findsOneWidget);
    expect(find.byKey(const Key('sticker-target-pack-a')), findsNothing);
    expect(find.byKey(const Key('sticker-target-pack-c')), findsNothing);

    await tester.tap(find.byKey(const Key('sticker-target-pack-b')));
    await _settle(tester);

    expect(store.added, <String>['pack-a-0->pack-b']);

    // الملصق بقى في الحزمة التانية، وبنفس مسار الملف (مفيش نسخة).
    await _openPackTab(tester, 'pack-b');
    expect(find.byKey(const ValueKey<String>('sticker_tile_copy-pack-a-0')),
        findsOneWidget);
  });

  testWidgets('حزمة حد تاني مش بتعرض كهدف — مفيش إضافة لحزمة مش بتاعتي',
      (tester) async {
    final store = _Store(
      <StickerPack>[
        _pack('pack-a', 'حزمة أ'),
        _pack('pack-c', 'حزمة حد تاني', ownerId: 'other'),
      ],
    );
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    await tester.tap(find.byKey(const Key('sticker-action-add-to-pack')));
    await _settle(tester);

    // مفيش حزمة تانية بتاعتي، فالشيت بيقول كده بدل ما يفتح على الفاضي.
    expect(find.byKey(const Key('sticker-target-empty')), findsOneWidget);
    expect(find.byKey(const Key('sticker-target-pack-c')), findsNothing);
    expect(store.added, isEmpty);
  });

  testWidgets('السيرفر رفض الإضافة (42501): مفيش إضافة والسبب بيبان',
      (tester) async {
    final store = _Store(
      <StickerPack>[_pack('pack-a', 'حزمة أ'), _pack('pack-b', 'حزمة ب')],
      refuseAdd: true,
    );
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    await tester.tap(find.byKey(const Key('sticker-action-add-to-pack')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('sticker-target-pack-b')));
    await _settle(tester);

    expect(store.added, <String>['pack-a-0->pack-b']);
    expect(find.textContaining('مش قادر أضيف الملصق'), findsOneWidget);

    // الحزمة التانية ما اتغيّرتش.
    await _openPackTab(tester, 'pack-b');
    expect(find.byKey(const ValueKey<String>('sticker_tile_copy-pack-a-0')),
        findsNothing);
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-b-0')),
        findsOneWidget);
  });

  testWidgets('تعديل الملصق: الإيموجي بيتحفظ على السيرفر', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');

    await tester.tap(find.byKey(const Key('sticker-action-edit')));
    await _settle(tester);

    expect(find.text('تعديل الملصق'), findsOneWidget);
    expect(find.text('الصورة نفسها ما بتتغيّرش من هنا.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('sticker-edit-emojis')), '😀');
    await tester.tap(find.byKey(const Key('sticker-edit-save')));
    await _settle(tester);

    expect(store.edits, <String>['pack-a-0:😀']);
  });

  testWidgets('اقتراح إيموجي: الضغط بيضيفه للحقل والبيتحفظ', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-edit')));
    await _settle(tester);

    await tester.tap(find.byKey(const Key('sticker-emoji-chip-😀')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('sticker-emoji-chip-🔥')));
    await _settle(tester);

    final TextField field = tester.widget<TextField>(
      find.byKey(const Key('sticker-edit-emojis')),
    );
    expect(field.controller!.text, '😀 🔥');

    await tester.tap(find.byKey(const Key('sticker-edit-save')));
    await _settle(tester);
    expect(store.edits, <String>['pack-a-0:😀 🔥']);
  });

  // الإضافة كانت بتنجح في صمت: الحزمة الهدف بتتغير في تاب تاني، فالمستخدم
  // مش شايف إن حاجة حصلت. المطلوب تأكيد واضح بعد النجاح.
  testWidgets('إضافة ملصق لحزمة: تأكيد بيظهر بعد النجاح', (tester) async {
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ', count: 2),
      _pack('pack-b', 'حزمة ب', count: 2),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.text('إضافة إلى حزمة الملصقات'));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('sticker-target-pack-b')));
    await _settle(tester);

    expect(store.added, isNotEmpty, reason: 'الملصق ما اتضافش للحزمة');
    expect(find.text('اتضاف لحزمة «حزمة ب»'), findsOneWidget,
        reason: 'الإضافة نجحت من غير أي تأكيد للمستخدم');
  });

  testWidgets('ترتيب الملصقات: سحب الصفوف بيحفظ position على السيرفر',
      (tester) async {
    final store = _Store(
      <StickerPack>[_pack('pack-a', 'حزمة أ', count: 3)],
      caps: const StickerCapabilities(
        addToPack: true,
        editSticker: true,
        reorderStickers: true,
      ),
    );
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // زر الترتيب موجود في لوحة الإدارة.
    await tester.tap(
      find.byKey(const ValueKey<String>('sticker_pack_reorder_button')),
    );
    await _settle(tester);
    expect(find.text('ترتيب الملصقات'), findsWidgets);
    // السحب متاح (مقبض لكل صف) والزرارين كمان.
    expect(
      find.byKey(const ValueKey<String>('sticker-reorder-handle-pack-a-0')),
      findsOneWidget,
    );

    // تنزيل أول صف خطوة واحدة.
    await tester.tap(
      find.byKey(const ValueKey<String>('sticker-reorder-down-pack-a-0')),
    );
    await _settle(tester);

    await tester.tap(find.byKey(const Key('sticker-reorder-save')));
    await _settle(tester);

    expect(store.reorders, <String>['pack-a:pack-a-1,pack-a-0,pack-a-2']);
  });

  testWidgets('ترتيب الملصقات مخفي لما الدالة مش موجودة', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(
      find.byKey(const ValueKey<String>('sticker_pack_reorder_button')),
      findsNothing,
    );
  });

  testWidgets('بحث في الحزم: بيفلتر بالاسم', (tester) async {
    final store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ'),
      _pack('pack-b', 'حزمة ب'),
      _pack('pack-c', 'حزمة ج'),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-add-to-pack')));
    await _settle(tester);

    expect(find.byKey(const Key('sticker-target-pack-b')), findsOneWidget);
    expect(find.byKey(const Key('sticker-target-pack-c')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('sticker-target-search')), 'ب');
    await _settle(tester);
    expect(find.byKey(const Key('sticker-target-pack-b')), findsOneWidget);
    expect(find.byKey(const Key('sticker-target-pack-c')), findsNothing);

    await tester.enterText(
        find.byKey(const Key('sticker-target-search')), 'مفيش');
    await _settle(tester);
    expect(find.byKey(const Key('sticker-target-no-match')), findsOneWidget);
  });

  testWidgets('مدى التعديل بيبان في الشاشة: كل الحزم ولا الحزمة دي',
      (tester) async {
    final _Store single = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
    await _pump(tester, single);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-edit')));
    await _settle(tester);
    expect(
        find.text('التعديل بيمشي على الملصق في الحزمة دي بس.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sticker-emoji-chip-😀')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('sticker-edit-save')));
    await _settle(tester);
    expect(single.edits, <String>['pack-a-0:😀']);
    expect(single.editsEverywhere, isEmpty);

    final _Store everywhere = _Store(
      <StickerPack>[_pack('pack-a', 'حزمة أ')],
      caps: const StickerCapabilities(
        addToPack: true,
        editSticker: true,
        editAllPacks: true,
      ),
    );
    await _pump(tester, everywhere);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-edit')));
    await _settle(tester);
    expect(find.text('التعديل بيمشي على الملصق في كل حزمك.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('sticker-emoji-chip-🔥')));
    await _settle(tester);
    await tester.tap(find.byKey(const Key('sticker-edit-save')));
    await _settle(tester);
    expect(everywhere.editsEverywhere, <String>['pack-a-0:🔥']);
    expect(everywhere.edits, isEmpty);
  });

  testWidgets('إزالة ملصق في أكتر من حزمة: الرسالة بتقول «الحزمة دي بس»',
      (tester) async {
    // نفس الملف في الحزمتين: الملصق اتحاد لحزمة تانية قبل كده.
    final _Store store = _Store(<StickerPack>[
      _pack('pack-a', 'حزمة أ'),
      const StickerPack(
        id: 'pack-b',
        name: 'حزمة ب',
        ownerId: 'me',
        stickers: <StickerItem>[
          StickerItem(
            id: 'copy-pack-a-0',
            path: 'https://example.invalid/pack-a-0.webp',
          ),
        ],
      ),
    ]);

    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-delete')));
    await _settle(tester);

    expect(find.textContaining('من الحزمة دي بس'), findsOneWidget);
  });

  testWidgets('إزالة ملصق في حزمة واحدة: الرسالة زي ما كانت', (tester) async {
    final store = _Store(<StickerPack>[_pack('pack-a', 'حزمة أ')]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');
    await _longPressSticker(tester, 'pack-a-0');
    await tester.tap(find.byKey(const Key('sticker-action-delete')));
    await _settle(tester);

    expect(find.textContaining('من الحزمة دي بس'), findsNothing);
    expect(
      find.text('هيتشال من الحزمة، والرسايل اللي اتبعتت بيه مش هتتأثر.'),
      findsOneWidget,
    );
  });
}
