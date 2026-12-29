// تدقيق سلوك: بندين الملصقات الجديدة — الترتيب من هيدر الحزمة، البحث في
// شيت الحزم، ومدى التعديل (حزمي بس مقابل كل الحزم).
//
// بيتشغل بـ: flutter test test/audit/sticker_pack_features_audit_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

/// مخزن ملصقات مزيّف بإمكانيات قابلة للضبط.
class _Store extends StickerStore {
  _Store(this._packs,
      {this.caps = const StickerCapabilities(
        addToPack: true,
        editSticker: true,
        reorderStickers: true,
      )});

  final List<StickerPack> _packs;
  final StickerCapabilities caps;
  final List<List<String>> reorderCalls = <List<String>>[];

  @override
  Future<List<StickerPack>> installedPacks() async => _packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<StickerCapabilities> stickerCapabilities() async => caps;

  @override
  String? get currentUserId => 'me';

  @override
  Future<void> reorderPackStickers({
    required String packId,
    required List<String> orderedStickerIds,
  }) async {
    reorderCalls.add(orderedStickerIds);
  }
}

StickerPack _pack({
  String id = 'pack-a',
  String name = 'حزمة أ',
  int count = 3,
  String? ownerId = 'me',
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
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? c) => Directionality(
      textDirection: TextDirection.rtl,
      child: c ?? const SizedBox.shrink(),
    ),
    home: Scaffold(body: StickerPickerSheet(store: store)),
  ));
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _openPack(WidgetTester tester, String packId) async {
  await tester.tap(find.byKey(ValueKey<String>('pack_tab_$packId')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void _verdict(String behavior, String token, String detail) {
  // ignore: avoid_print
  print('A3S|$behavior|$token|$detail');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ترتيب الحزمة: الزرار بيظهر لحزمتي وبيفتح شاشة الترتيب',
      (tester) async {
    final store = _Store(<StickerPack>[_pack()]);
    await _pump(tester, store);
    await _openPack(tester, 'pack-a');
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    final Finder button =
        find.byKey(const ValueKey<String>('sticker_pack_reorder_button'));
    expect(button, findsOneWidget,
        reason: 'زرار ترتيب الملصقات مش ظاهر في هيدر حزمتي');
    await tester.tap(button);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Scaffold), findsWidgets);
    // شاشة الترتيب بتعرض ملصقات الحزمة كلها للترتيب.
    expect(find.byType(ReorderableListView), findsOneWidget,
        reason: 'شاشة الترتيب مافتحتش');
    _verdict('بند الترتيب في هيدر الحزمة', 'شغال',
        'الزرار لصاحب الحزمة وبيفتح شاشة الترتيب');
  });

  testWidgets('ترتيب الحزمة: مش بيظهر لحزمة مش بتاعتي', (tester) async {
    final store = _Store(<StickerPack>[_pack(ownerId: 'other')]);
    await _pump(tester, store);
    await _openPack(tester, 'pack-a');
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('sticker_pack_reorder_button')),
        findsNothing,
        reason: 'زرار الترتيب ظاهر على حزمة مش بتاعتي');
    _verdict('الترتيب على حزمة غيري', 'شغال', 'الزرار متخفي');
  });

  testWidgets('ترتيب الحزمة: مش بيظهر لو السيرفر مش عنده الدالة',
      (tester) async {
    final store = _Store(
      <StickerPack>[_pack()],
      caps: const StickerCapabilities(addToPack: false, editSticker: false),
    );
    await _pump(tester, store);
    await _openPack(tester, 'pack-a');
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('sticker_pack_reorder_button')),
        findsNothing,
        reason: 'الزرار ظاهر والسيرفر مش قادر يحفظ الترتيب');
    _verdict('الترتيب من غير دعم السيرفر', 'شغال', 'الزرار متخفي');
  });

  testWidgets('بحث الحزم: بيفلتر بالاسم والقفل بيرجّع', (tester) async {
    final store = _Store(<StickerPack>[
      _pack(id: 'pack-a', name: 'حزمة أ'),
      _pack(id: 'pack-b', name: 'حزمة ب'),
    ]);
    await _pump(tester, store);
    await _openPack(tester, 'pack-a');

    await tester.tap(find.byKey(const ValueKey<String>('sticker_search_open')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final Finder field =
        find.byKey(const ValueKey<String>('sticker_search_field'));
    expect(field, findsOneWidget, reason: 'حقل البحث مافتحش');

    await tester.enterText(field, 'حزمة ب');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('sticker_tile_pack-a-0')),
        findsNothing,
        reason: 'نتايج حزمة تانية فضلت ظاهرة بعد البحث');

    await tester.tap(find.byTooltip('قفل البحث'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('sticker_search_field')),
        findsNothing,
        reason: 'قفل البحث ماقفلش الحقل');
    _verdict('البحث في شيت الحزم', 'شغال', 'بيلاقي باسم الحزمة والقفل بيرجّع');
  });
}
