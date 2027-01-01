import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// بحث الملصقات بيفلتر فعلًا — في كل الحزم، وباسم الملصق.
///
/// قبل الإصلاح: الفلترة كانت على التاب المفتوح بس وبمطابقة `emojis` (فاضي
/// في الحزمة المدمجة) أو اسم الحزمة. فكتابة اسم ملصق كانت بتفضي الشبكة
/// وتطلّع حالة «لسه مفيش ملصقات أخيرة».
///
/// flutter test test/sticker_search_filter_test.dart

class _FakeStore extends StickerStore {
  _FakeStore({required this.packs});

  final List<StickerPack> packs;

  @override
  Future<List<StickerPack>> installedPacks() async => packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];

  @override
  Future<bool> toggleFavorite(String stickerId,
          {required bool isFavorite}) async =>
      isFavorite;

  @override
  Future<void> removePack(String packId) async {}

  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {}
}

// ملصقان في حزمة اسمها مالوش علاقة بكلمة البحث: المطابقة لازم تبقى على
// اسم الملصق نفسه (id) مش على اسم الحزمة.
const StickerPack _pack = StickerPack(
  id: 'pack-a',
  name: 'حزمة أ',
  stickers: <StickerItem>[
    StickerItem(id: 'smiling_heart', path: 'https://example.invalid/s1.webp'),
    StickerItem(id: 'angry_face', path: 'https://example.invalid/s2.webp'),
  ],
);

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  Future<void> openPanel(WidgetTester tester) async {
    final _FakeStore store = _FakeStore(packs: const <StickerPack>[_pack]);
    final RecentStickersStore recents = RecentStickersStore();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      body: StickerPickerSheet(store: store, recentStore: recents),
    )));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openSearch(WidgetTester tester) async {
    // BUILD-013: نفس سبب `sticker_search_test`، الحقل بيتولد بعد فتح البحث.
    final Finder field =
        find.byKey(const ValueKey<String>('sticker_search_field'));
    if (field.evaluate().isEmpty) {
      await tester
          .tap(find.byKey(const ValueKey<String>('sticker_search_open')));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }
  }

  testWidgets('الكتابة في البحث بتفلتر على اسم الملصق', (WidgetTester tester) async {
    await openPanel(tester);
    // الشبكة ظاهرة قبل البحث.
    expect(find.byType(GridView), findsOneWidget);

    await openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('sticker_search_field')),
      'heart',
    );
    await tester.pump(const Duration(milliseconds: 300));

    // نتيجة واحدة ظاهرة، والحالة الفاضية مالهاش لازمة.
    expect(find.byType(GridView), findsOneWidget,
        reason: 'البحث لازم يفلتر مش يفضي الشبكة');
    expect(find.text('لسه مفيش ملصقات أخيرة'), findsNothing);
    expect(find.text('مفيش نتايج لـ«heart»'), findsNothing);
  });

  testWidgets('بحث مفيش عليه نتايج بيقول كده صريح', (WidgetTester tester) async {
    await openPanel(tester);
    await openSearch(tester);
    await tester.enterText(
      find.byKey(const ValueKey<String>('sticker_search_field')),
      'zzz',
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('مفيش نتايج لـ«zzz»'), findsOneWidget,
        reason: 'الرسالة لازم تتكلم عن البحث، مش عن تاب فاضي');
    expect(find.text('لسه مفيش ملصقات أخيرة'), findsNothing);
  });
}
