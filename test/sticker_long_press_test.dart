// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_pack_preview_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';

/// الضغط المطوّل على ملصق (فريم `g_305`).
///
/// الشيت بيرسم الصفوف اللي ليها فعل حقيقي بس: المفضلة، عرض الحزمة، نقل
/// الحزمة للأعلى، وإزالة. «إضافة لحزمة/تعديل» (patch_140) بيظهروا بس لما
/// السيرفر يقول إن الدالة والصلاحية موجودين — التستات هنا بمخزن مابيعرّفش
/// الإمكانيات، فالحالة المقاسة هي «الباتش مش مطبَّق».

class _FakeStore extends StickerStore {
  _FakeStore(this._packs);

  final List<StickerPack> _packs;
  final List<String> favorites = <String>[];
  final List<List<String>> reorders = <List<String>>[];

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<bool> toggleFavorite(String stickerId, {required bool isFavorite}) async {
    favorites.add('$stickerId:$isFavorite');
    return !isFavorite;
  }

  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {
    reorders.add(orderedPackIds);
  }
}

StickerItem _sticker(String id) =>
    StickerItem(id: id, path: 'https://example.invalid/$id.webp');

StickerPack _pack(String id, String name, int count) => StickerPack(
      id: id,
      name: name,
      stickers: <StickerItem>[for (var i = 0; i < count; i++) _sticker('$id-$i')],
    );

Future<void> _pump(WidgetTester tester, StickerStore store) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: StickerPickerSheet(store: store))),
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

void main() {
  testWidgets('الضغط المطوّل بيفتح شيت فيه الصفوف الحقيقية بس',
      (tester) async {
    final store = _FakeStore(<StickerPack>[
      _pack('pack-a', 'حزمة أ', 2),
      _pack('pack-b', 'حزمة ب', 2),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');

    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    // صور الشبكة مش بتخلص تحميل، فبنعدّد pumps بدل pumpAndSettle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('حزمة أ'), findsWidgets);
    expect(find.text('ضيف للمفضلة'), findsOneWidget);
    expect(find.text('عرض حزمة الملصقات'), findsOneWidget);
    // الحزمة دي أول واحدة في الترتيب، فمفيش «نقل إلى الأعلى» — الصف
    // بيظهر بس لما تكون فيه حزمة قبلها.
    expect(find.text('نقل إلى الأعلى'), findsNothing);
    // «إزالة» موجودة (بتنادي السيرفر). «إضافة إلى حزمة الملصقات» و«تعديل»
    // (patch_140) مش مرسومين هنا لأن المخزن ده مابيرجعش إمكانيات: البند
    // بيظهر بس لما السيرفر يأكد إن الدالة والصلاحية موجودين.
    expect(find.text('إزالة'), findsOneWidget);
    expect(find.text('إضافة إلى حزمة الملصقات'), findsNothing);
    expect(find.text('تعديل'), findsNothing);
  });

  testWidgets('المفضلة من الشيت بتنادي المخزن', (tester) async {
    final store = _FakeStore(<StickerPack>[_pack('pack-a', 'حزمة أ', 2)]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');

    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    // صور الشبكة مش بتخلص تحميل، فبنعدّد pumps بدل pumpAndSettle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('sticker-action-favorite')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.favorites, <String>['pack-a-0:false']);
  });

  testWidgets('عرض الحزمة بيفتح شاشة الحزمة بكل ملصقاتها', (tester) async {
    final store = _FakeStore(<StickerPack>[_pack('pack-a', 'حزمة أ', 3)]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-a');

    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')));
    // صور الشبكة مش بتخلص تحميل، فبنعدّد pumps بدل pumpAndSettle.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('sticker-action-open-pack')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byType(StickerPackPreviewScreen), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
  });

  testWidgets('نقل إلى الأعلى بيحفظ الترتيب بالحزمة الأولى', (tester) async {
    final store = _FakeStore(<StickerPack>[
      _pack('pack-a', 'حزمة أ', 1),
      _pack('pack-b', 'حزمة ب', 1),
    ]);
    await _pump(tester, store);
    await _openPackTab(tester, 'pack-b');

    await tester.longPress(
        find.byKey(const ValueKey<String>('sticker_tile_pack-b-0')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('sticker-action-move-top')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.reorders.last.first, 'pack-b');
  });
}
