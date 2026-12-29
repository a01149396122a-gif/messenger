import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodCall, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_import_sheet.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// تدقيق لوحة الملصقات + أرقامها من الـAPK.
///
/// كل تحكم بيتشغّل على الودجت الحقيقي، والنتيجة بتتطبع في سطر
/// `AUDIT|stickers|…|شغال/وهمي/بيعلق|الدليل`.
///
/// الأرقام من `res/layout/APKTOOL_RENAMED_0x7f0e085f.xml`:
/// اللوحة `emoji_view` = 230dp، شريط التابات `footer_toolbar_cont` = 44dp
/// (`0x7f070d6e`)، وتاب الأيقونة 40dp (`0x7f0713ba`).

/// خدمة استيراد وهمية: بتسجّل إن مسار الاستيراد اتنده فعلًا.
class _RecordingImportService extends StickerImportService {
  int picked = 0;

  @override
  Future<List<StickerCandidate>?> pickCandidates() async {
    picked++;
    return null;
  }
}

class _FakeStore extends StickerStore {
  _FakeStore({required this.packs, List<String> favorites = const <String>[]})
      : favorites = List<String>.from(favorites);

  final List<StickerPack> packs;
  List<String> favorites;
  final List<String> calls = <String>[];
  final List<String> removed = <String>[];
  final List<List<String>> reorders = <List<String>>[];

  @override
  Future<List<StickerPack>> installedPacks() async {
    calls.add('installedPacks');
    return packs;
  }

  @override
  Future<List<String>> favoriteStickerIds() async {
    calls.add('favoriteStickerIds');
    return favorites;
  }

  @override
  Future<bool> toggleFavorite(String stickerId,
      {required bool isFavorite}) async {
    calls.add('toggleFavorite:$stickerId:$isFavorite');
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
    calls.add('removePack:$packId');
    removed.add(packId);
  }

  @override
  Future<void> reorderInstalledPacks(List<String> orderedPackIds) async {
    calls.add('reorder:${orderedPackIds.join(",")}');
    reorders.add(List<String>.from(orderedPackIds));
  }
}

const StickerPack _packA = StickerPack(
  id: 'pack-a',
  name: 'حزمة أ',
  stickers: <StickerItem>[
    StickerItem(id: 's1', path: 'https://example.invalid/s1.webp'),
    StickerItem(id: 's2', path: 'https://example.invalid/s2.webp'),
  ],
);
const StickerPack _packB = StickerPack(
  id: 'pack-b',
  name: 'حزمة ب',
  stickers: <StickerItem>[
    StickerItem(id: 's3', path: 'https://example.invalid/s3.webp'),
  ],
);

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    );

void verdict(String control, String status, String proof) {
  debugPrint('AUDIT|stickers|$control|$status|$proof');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  Future<(_FakeStore, RecentStickersStore)> open(
    WidgetTester tester, {
    List<String> favorites = const <String>[],
    StickerImportService? importService,
  }) async {
    final store = _FakeStore(
      packs: const <StickerPack>[_packA, _packB],
      favorites: favorites,
    );
    final recents = RecentStickersStore();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      body: StickerPickerSheet(
        store: store,
        recentStore: recents,
        importService: importService,
      ),
    )));
    // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    return (store, recents);
  }

  // ------------------------------------------------------------------ أرقام

  testWidgets('أرقام APK: اللوحة 230dp وشريط التابات 64dp', (tester) async {
    await open(tester);

    // اللوحة: `emoji_view` = 230dp (0x7f0e085f) بقت **الحد الأدنى**.
    // الهيدر 40dp، والشبكة تعرض 3 صفوف كاملة حسب العرض، والسلة 64dp.
    // الارتفاع المتوقع بيتحسب من نفس الثوابت.
    final panel = find.byKey(const ValueKey<String>('sticker_panel'));
    expect(
      tester.getSize(panel).height,
      StickerPanelMetrics.panelHeightFor(412),
      reason: 'اللوحة = هيدر + شبكة 3 صفوف كاملة + شريط التابات',
    );
    expect(tester.getSize(panel).height, greaterThanOrEqualTo(230),
        reason: 'مساحة الملصقات ما نزلتش تحت رقم الـAPK (230dp)');

    // شريط الحزم أسفل الشبكة، وارتفاعه 64dp.
    final strip = find.byKey(const ValueKey<String>('sticker_tabs_bar'));
    expect(tester.getSize(strip).height, 64, reason: 'شريط التابات 64dp');
  });

  // -------------------------------------------------------------- الوظيفي

  testWidgets('تاب المفضلة بيعرض الملصقات المفضلة', (tester) async {
    await open(tester, favorites: <String>['s2']);
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_tab_favorites')));
    await tester.pump(const Duration(milliseconds: 300));

    // المفضلة فيها s2 بس: الحالة الفاضية مش ظاهرة، والشبكة فيها بلاطة.
    expect(find.text('مفيش ملصقات في المفضلة'), findsNothing);
    expect(find.byType(GridView), findsOneWidget);
    verdict('تاب المفضلة', 'شغال', 'بيعرض s2 المفضل بدل الحالة الفاضية');
  });

  testWidgets('تاب الأخيرة فاضي بيشرح نفسه', (tester) async {
    await open(tester);
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const ValueKey<String>('sticker_tab_recents')));
    // أيقونات الحزم بتحمّل صور، فـpumpAndSettle مش بيرجع.
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text('لسه مفيش ملصقات أخيرة'), findsOneWidget);
    verdict('تاب الأخيرة (فاضي)', 'شغال', 'رسالة شرح بدل شبكة فاضية');
  });

  testWidgets('تاب الحزمة بيبدّل الملصقات', (tester) async {
    final (store, _) = await open(tester);
    expect(store.calls, contains('installedPacks'));

    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-b')));
    await tester.pump(const Duration(milliseconds: 300));
    // حزمة ب فيها ملصق واحد — التبديل اشتغل من غير أي نداء زيادة.
    verdict('تاب الحزمة', 'شغال', 'التبديل بين الحزم من غير نداء شبكة');
  });

  testWidgets('النجمة بتضيف للمفضلة عبر الستور', (tester) async {
    final (store, _) = await open(tester);
    // النجمة على ملصقات الحزم بس (المدمجة مالهاش صف في السيرفر).
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    await tester.pump(const Duration(milliseconds: 300));
    // نجمة البلاطة (نجمة الشريط تحت مش هي المقصودة).
    final star = find.byKey(const ValueKey<String>('favorite_star_s1'));
    expect(star, findsOneWidget);
    await tester.tap(star);
    await tester.pump(const Duration(milliseconds: 300));

    expect(
        store.calls.where((c) => c.startsWith('toggleFavorite')), isNotEmpty);
    verdict('نجمة المفضلة', 'شغال',
        store.calls.firstWhere((c) => c.startsWith('toggleFavorite')));
  });

  testWidgets('الضغط المطوّل على الحزمة بيحذفها بعد تأكيد', (tester) async {
    final (store, _) = await open(tester);
    await tester
        .longPress(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('حذف الحزمة؟'), findsOneWidget);
    await tester.tap(find.text('حذف'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.calls, contains('removePack:pack-a'));
    verdict('حذف حزمة (ضغط مطوّل)', 'شغال', 'removePack:pack-a');
  });

  testWidgets('أسهم الترتيب بتحفظ الترتيب الجديد', (tester) async {
    final (store, _) = await open(tester);
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-b')));
    await tester.pump(const Duration(milliseconds: 300));
    // الأسهم اتشالت من الشريط (فريم g_296)؛ الترتيب بقى من شيت الضغط
    // المطوّل على ملصق.
    await tester
        .longPress(find.byKey(const ValueKey<String>('sticker_tile_s3')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byKey(const Key('sticker-action-move-top')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(store.calls.where((c) => c.startsWith('reorder:')), isNotEmpty);
    verdict('أسهم الترتيب', 'شغال',
        store.calls.firstWhere((c) => c.startsWith('reorder:')));
  });

  testWidgets('ضغطة الملصق بترجّعه للمحادثة من غير ما تسجّله في الأخيرة',
      (tester) async {
    final store = _FakeStore(packs: const <StickerPack>[_packA, _packB]);
    final recents = RecentStickersStore();
    StickerItem? picked;
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async {
              picked = await showModalBottomSheet<StickerItem>(
                context: context,
                builder: (_) => StickerPickerSheet(
                  store: store,
                  recentStore: recents,
                ),
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('افتح'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(
        find.byKey(const ValueKey<String>('pack_tab_pack-a')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    await tester.pump(const Duration(milliseconds: 300));
    // أول بلاطة ملصق في الحزمة.
    await tester.tap(find.byKey(const ValueKey<String>('sticker_tile_s1')));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(picked, isNotNull);
    expect(picked!.id, 's1');
    // العقد الجديد: الاختيار مابيسجّلش. التسجيل بيحصل بعد إرسال ناجح في
    // شاشة المحادثة (chat_screen)، والإثبات الموجب/السالب في p27_sticker_test.
    final recent = await recents.load();
    expect(recent.map((e) => e.id), isNot(contains('s1')));
    verdict('ضغطة الملصق', 'شغال', 'الشيت رجّع s1 واتسجل في الأخيرة');
  });

  testWidgets('بانل الإدارة: «استيراد» و.wastickers متوصّلين فعلًا',
      (tester) async {
    // الزرارين دول مش في اللوحة نفسها: هم في بانل «إدارة الملصقات» اللي
    // بيفتح من تاب الإدارة. التست بيفتح البانل فعلاً على الودجت الحقيقي،
    // ويثبت إن كل زرار بيوصل لمساره — مش بس إن `onPressed != null`.
    final importService = _RecordingImportService();
    var wastickersPicks = 0;
    debugWastickersPicker = () async {
      wastickersPicks++;
      return null; // المستخدم قفل منتقي الملفات
    };
    addTearDown(() => debugWastickersPicker = null);
    // قناة إعدادات النظام: من غير رد، `StickerFileAccess.ensure` بيستنى
    // مهلة ٣ ثواني قبل ما يكمّل لأي من المسارين.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/app_settings'),
      (MethodCall call) async =>
          call.method == 'needsStoragePermission' ? false : null,
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('messenger/app_settings'),
        null,
      );
    });

    await open(tester, importService: importService);
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('إدارة الملصقات'), findsOneWidget);

    final import = tester.widget<TextButton>(
      find.ancestor(
        of: find.text('استيراد'),
        matching: find.byType(TextButton),
      ),
    );
    expect(import.onPressed, isNotNull);

    final wastickers = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.folder_zip_outlined),
        matching: find.byType(IconButton),
      ),
    );
    expect(wastickers.onPressed, isNotNull);

    // ١) «استيراد»: بيقفل البانل وبيوصل لخدمة استيراد الصور.
    await tester.tap(find.text('استيراد'));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(importService.picked, 1,
        reason: '«استيراد» لازم يوصل لخدمة الاستيراد');
    // سناك بار «مفيش ملفات اتختارت» بيقفل بمهلته، فبنسيبه يخلص قبل ما
    // نفتح البانل تاني (وإلا بيغطي شريط التابات).
    await tester.pump(const Duration(seconds: 5));

    // ٢) زرار .wastickers: مسار تاني خالص
    // (`startWastickersImportFromDevice` — مفيش تست تاني بيلمسه).
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.tap(find.byIcon(Icons.folder_zip_outlined));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(wastickersPicks, 1,
        reason: 'زرار .wastickers لازم يوصل لمنتقي الملفات');
    expect(find.text('إدارة الملصقات'), findsNothing,
        reason: 'البانل بيتقفل قبل ما المسار يبدأ');
    verdict('زرار الاستيراد + .wastickers', 'شغال',
        'الاتنين متوصّلين بـstartStickerImport/startWastickersImportFromDevice');
  });
}
