import 'dart:io';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';
import 'package:messenger/data/recent_stickers_store.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/design/app_motion.dart';
import 'package:messenger/features/chat/sticker_editor_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «إنشاء ملصق» في لوحة الملصقات: البلاطة، ومنتقي المعرض، والحفظ في
/// «ملصقاتي»، وبعدها الملصق بيبان في الشبكة — من غير أي شبكة ولا سيرفر.
///
/// البلاطة بتفتح منتقي الصور من [MediaService.pickImage]، والاختبارات بتحط
/// [MediaService.debugGalleryPicker] (نفس الخطّاف اللي اختبارات المرفقات
/// بتستخدمه) فالصورة بتيجي من `test/fixtures/pink.png`.
///
/// الحفظ بيدخل [StickerPackSink] وهمي، والوهمي ده بيكتب في [_FakeStore]؛
/// والشيت بيقرا من نفس المخزن، فإعادة فتحه بتقرا الملصق اللي اتحفظ فعلًا.

/// مسار أصل حقيقي — عشان البلاطة ترسم من غير أي طلب شبكة.
const String _assetSticker = 'assets/stickers/fluent/love_16.webp';

class _FakeStore extends StickerStore {
  _FakeStore([List<StickerPack>? packs]) : packs = packs ?? <StickerPack>[];

  List<StickerPack> packs;

  /// يخلّي `installedPacks` ترمي — الطريق الوحيد لشاشة «مفيش ملصقات» في
  /// الاختبار، لأن حزمة الأصول المدمجة بتتحمّل دايمًا من الـbundle.
  bool fail = false;

  int loads = 0;

  @override
  Future<List<StickerPack>> installedPacks() async {
    loads++;
    if (fail) throw StateError('offline');
    return List<StickerPack>.of(packs);
  }

  @override
  Future<List<String>> favoriteStickerIds() async => const <String>[];

  void addPack(StickerPack pack) => packs = <StickerPack>[...packs, pack];

  /// بتحاكي صف `stickers` اللي السيرفر بيكتبه: الملصق بيضاف لحزمته.
  void addSticker({required String packId, required String stickerPath}) {
    packs = <StickerPack>[
      for (final pack in packs)
        if (pack.id == packId)
          StickerPack(
            id: pack.id,
            name: pack.name,
            trayPath: pack.trayPath,
            stickers: <StickerItem>[
              ...pack.stickers,
              // الـid هو مسار التخزين (زي السيرفر)، والرسم من أصل محلي.
              StickerItem(id: stickerPath, path: _assetSticker),
            ],
          )
        else
          pack,
    ];
  }
}

/// sink وهمي بيكتب في [_FakeStore] بدل Supabase.
class _FakeSink implements StickerPackSink {
  _FakeSink(this.store);

  final _FakeStore store;
  final List<String> calls = <String>[];
  String packId = 'pack-mine';
  String? lastPath;
  Uint8List? bytes;
  String? contentType;

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    calls.add('createPack:$ownerId:$name');
    store.addPack(StickerPack(id: packId, name: name, ownerId: ownerId));
    return packId;
  }

  @override
  Future<void> setTray({
    required String packId,
    required String path,
    required Uint8List bytes,
  }) async {
    calls.add('setTray');
  }

  @override
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  }) async {
    calls.add('upload:$contentType');
    this.contentType = contentType;
    this.bytes = bytes;
    lastPath = path;
  }

  @override
  Future<void> insertStickers({
    required List<Map<String, dynamic>> rows,
  }) async {
    calls.add('insert:${rows.length}');
    for (final row in rows) {
      store.addSticker(
        packId: row['pack_id'] as String,
        stickerPath: row['path'] as String,
      );
    }
  }

  @override
  Future<void> attachPack({
    required String userId,
    required String packId,
  }) async {
    calls.add('attach:$userId:$packId');
  }

  @override
  Future<void> deletePack({required String packId}) async {
    calls.add('deletePack');
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {}
}

/// خدمة استيراد وهمية: بتسجّل إن زرار الاستيراد وصل للاستيراد فعلًا.
class _RecordingImportService extends StickerImportService {
  int picked = 0;

  @override
  Future<List<StickerCandidate>?> pickCandidates() async {
    picked++;
    return null;
  }
}

const StickerPack _myPack = StickerPack(
  id: 'pack-a',
  name: 'حزمة أ',
  stickers: <StickerItem>[
    StickerItem(id: 'a1', path: _assetSticker),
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

/// بايتات الـWebP الحقيقية، مقروءة مرة واحدة خارج الـfake async.
///
/// الـI/O الحقيقي ما بيكملش جوه زمن الاختبار الوهمي، فقراءة الملف لازم
/// تحصل في [WidgetTester.runAsync]. البايتات نفسها حقيقية ومفيش أي تزييف.
Uint8List _webpBytes = Uint8List(0);
Future<void> _loadWebp(WidgetTester tester) async {
  if (_webpBytes.isNotEmpty) return;
  await tester.runAsync(() async {
    _webpBytes = await File('test/fixtures/sticker-512.webp').readAsBytes();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // قناة إعدادات النظام: من غير رد، `StickerFileAccess.ensure` بيستنى
    // مهلة ٣ ثواني قبل ما يكمّل. الرد هنا نفس رد الجهاز: مش محتاج إذن.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/app_settings'),
      (MethodCall call) async =>
          call.method == 'needsStoragePermission' ? false : null,
    );
    MediaService.debugGalleryPicker = () async => PickedMedia(
          file: File('test/fixtures/pink.png'),
          name: 'pink.png',
          mime: 'image/png',
          size: File('test/fixtures/pink.png').lengthSync(),
          isImage: true,
        );
  });

  tearDown(() {
    MediaService.debugGalleryPicker = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('messenger/app_settings'),
      null,
    );
  });

  /// شاشة مضيفة فيها زرار بيفتح اللوحة بالطريق الحقيقي (`showAppSheet`).
  Future<void> host(WidgetTester tester, WidgetBuilder sheet) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (BuildContext context) => Center(
          child: TextButton(
            onPressed: () => showAppSheet<Object>(
              context: context,
              isScrollControlled: true,
              useRootNavigator: true,
              builder: sheet,
            ),
            child: const Text('افتح اللوحة'),
          ),
        ),
      ),
    )));
  }

  /// فتح اللوحة والاستقرار عليها (أيقونات الحزم بتحمّل صور).
  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.text('افتح اللوحة'));
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets(
      'دورة كاملة من حساب جديد: البلاطة ← المعرض ← المحرّر ← الحفظ ← الملصق',
      (tester) async {
    // مستخدم جديد فعلًا: قراءة الحزم نجحت ورجّعت **صفر** حزم مستخدم
    // (مش استثناء). الشبكة بتبقى فيها حزمة الأصول المدمجة بس، والبلاطة
    // أول خلية — يعني دي أول مرة المستخدم يعمل ملصق.
    final store = _FakeStore();
    final sink = _FakeSink(store);
    final recents = RecentStickersStore();
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: recents,
        sink: sink,
        ownerId: 'u1',
        imageConverter: (_) async => _webpBytes,
      ),
    );
    await openSheet(tester);

    // ١) البلاطة موجودة في تاب الحزمة.
    final create = find.byKey(const ValueKey<String>('sticker_create_tile'));
    expect(create, findsOneWidget);

    // ٢) الضغط عليها بيفتح المعرض (الخطّاف) والمحرّر على الصورة نفسها.
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);

    // ٣) الحفظ بيمشي على الـsink الوهمي.
    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    // زر الحفظ بيعرض مؤشر دائري غير محدَّد المدة أثناء الحفظ، فـpumpAndSettle
    // عمره ما بيستقر. بنتقدّم بعدد إطارات محدود بدل انتظار استقرار مستحيل.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(sink.calls, contains('createPack:u1:ملصقاتي'));
    expect(sink.calls, contains('upload:image/webp'));
    expect(sink.calls, contains('insert:1'));
    expect(sink.calls, contains('attach:u1:pack-mine'));
    expect(sink.contentType, 'image/webp');
    expect(sink.lastPath, endsWith('.webp'));
    // المحرّر قفل ورجع للوحة.
    expect(find.byType(StickerEditorScreen), findsNothing);
    expect(find.byKey(const ValueKey<String>('sticker_panel')), findsOneWidget);
    final String savedPath = sink.lastPath!;

    // ٤) فك المضيف وإعادة فتحه يقرأ الملصق المحفوظ من المخزن الوهمي.
    await tester.pumpWidget(const SizedBox.shrink());
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: recents,
        sink: sink,
        ownerId: 'u1',
        imageConverter: (_) async => _webpBytes,
      ),
    );
    await openSheet(tester);
    // حزمة «ملصقاتي» اللي اتعملت وقت الحفظ ظهرت في شريط الحزم.
    final packTab = find.byKey(const ValueKey<String>('pack_tab_pack-mine'));
    expect(packTab, findsOneWidget);
    await tester.tap(packTab);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(
      find.byKey(ValueKey<String>('sticker_tile_$savedPath')),
      findsOneWidget,
      reason: 'الملصق اللي اتحفظ لازم يبان في شبكة «ملصقاتي»',
    );
  });

  testWidgets('التحديث فوري: الملصق الجديد بيبان في نفس اللوحة المفتوحة',
      (tester) async {
    // الاختبار اللي فوق بيثبت الحفظ عبر قفل اللوحة وفتحها. الاختبار ده
    // بيثبت الحاجة التانية: اللوحة بتحدّث نفسها **وهي مفتوحة** بعد الحفظ
    // (`await _load()` اللي بعد ما المحرّر يرجع). من غيره المستخدم لازم
    // يقفل اللوحة ويفتحها عشان يشوف ملصقه — وده اللي التست ده بيمسكه.
    final store = _FakeStore();
    final sink = _FakeSink(store);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: sink,
        ownerId: 'u1',
        imageConverter: (_) async => _webpBytes,
      ),
    );
    await openSheet(tester);

    // قبل الحفظ: مفيش حزمة «ملصقاتي» في شريط الحزم.
    final packTab = find.byKey(const ValueKey<String>('pack_tab_pack-mine'));
    expect(packTab, findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('sticker_create_tile')));
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pumpAndSettle();

    // ١) اللوحة ما اتقفلتش ولا اتفتحت تاني — نفس اللوحة.
    expect(
      find.byKey(const ValueKey<String>('sticker_panel')),
      findsOneWidget,
      reason: 'اللوحة لازم تفضل مفتوحة بعد الحفظ',
    );
    // ٢) الحزمة الجديدة ظهرت في الشريط من غير إعادة فتح.
    expect(
      packTab,
      findsOneWidget,
      reason: 'شريط الحزم لازم يتحدّث فورًا بعد الحفظ',
    );
    // ٣) والملصق نفسه اللي اتحفظ ظاهر في الشبكة دلوقتي.
    final savedPath = sink.lastPath!;
    await tester.tap(packTab);
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.byKey(ValueKey<String>('sticker_tile_$savedPath')),
      findsOneWidget,
      reason: 'الملصق الجديد لازم يبان في نفس اللوحة من غير قفل وفتح',
    );
  });

  testWidgets('إلغاء المعرض مابيفتحش المحرّر وبيرجّع الزرار شغال',
      (tester) async {
    final store = _FakeStore();
    final sink = _FakeSink(store);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: sink,
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);

    final create = find.byKey(const ValueKey<String>('sticker_create_tile'));
    // المستخدم قفل منتقي الصور: مفيش صورة.
    MediaService.debugGalleryPicker = () async => null;
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    expect(find.byType(StickerEditorScreen), findsNothing);
    expect(find.text('مش قادر أفتح المعرض'), findsNothing);
    expect(sink.calls, isEmpty);

    // والزرار اشتغل تاني: منتقي بيرجّع صورة → المحرّر بيفتح.
    MediaService.debugGalleryPicker = () async => PickedMedia(
          file: File('test/fixtures/pink.png'),
          name: 'pink.png',
          mime: 'image/png',
          size: File('test/fixtures/pink.png').lengthSync(),
          isImage: true,
        );
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);
  });

  testWidgets('قفل المحرّر من غير حفظ مابيحفظش حاجة والزرار بيرجع شغال',
      (tester) async {
    final store = _FakeStore();
    final sink = _FakeSink(store);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: sink,
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);

    final create = find.byKey(const ValueKey<String>('sticker_create_tile'));
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);

    // نقفل المحرّر من غير ما ندوس حفظ.
    Navigator.of(tester.element(find.byType(StickerEditorScreen))).pop();
    await tester.pumpAndSettle();
    expect(find.byType(StickerEditorScreen), findsNothing);
    expect(sink.calls, isEmpty, reason: 'مفيش حفظ من غير دوسة حفظ');
    expect(
        find.byKey(const ValueKey<String>('pack_tab_pack-mine')), findsNothing);

    // والزرار رجع شغال.
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);
  });

  testWidgets('البلاطة أول خلية في الشبكة (RTL: أول خلية على اليمين)',
      (tester) async {
    final store = _FakeStore();
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: _FakeSink(store),
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);

    final create = tester.getRect(
      find.byKey(const ValueKey<String>('sticker_create_tile')),
    );
    // أول ملصق حقيقي في الشبكة (حزمة الأصول) — مش أول InkWell، لأن
    // البلاطة نفسها InkWell.
    final stickerTiles = find.byWidgetPredicate(
      (Widget widget) =>
          widget is InkWell && '${widget.key}'.contains('sticker_tile_'),
    );
    expect(stickerTiles, findsWidgets);
    final firstSticker = tester.getRect(stickerTiles.first);
    // في RTL أول خلية في الصف هي الأيمن، فبلاطة الإنشاء لازم تبقى يمين
    // أول ملصق ومش على نفس السطر عموديًا بالغلط.
    expect(create.center.dx, greaterThan(firstSticker.center.dx));
    expect(create.center.dy, closeTo(firstSticker.center.dy, 1));
  });

  testWidgets('حزمة فاضية من غير ملصقات لسه بتعرض طريق لإنشاء ملصق',
      (tester) async {
    final store = _FakeStore(<StickerPack>[
      const StickerPack(id: 'pack-empty', name: 'حزمة فاضية'),
    ]);
    final sink = _FakeSink(store);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: sink,
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);

    // نروح على الحزمة الفاضية (حزمة الأصول هي تاب ٠).
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-empty')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final create = find.byKey(const ValueKey<String>('sticker_create_tile'));
    expect(create, findsOneWidget,
        reason: 'حزمة فاضية لازم تلاقي طريق تعمل منه أول ملصق');

    // والطريق ده شغال فعلًا، مش بلاطة بلا فعل.
    await tester.tap(create);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);
  });

  testWidgets('فشل قراءة الحزم: زرار الاستيراد شغال و«إنشاء ملصق» في الهيدر',
      (tester) async {
    final store = _FakeStore()..fail = true;
    final sink = _FakeSink(store);
    final importService = _RecordingImportService();
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        importService: importService,
        sink: sink,
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);

    expect(find.text('مفيش ملصقات لسه'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('sticker_create_tile')),
        findsNothing);

    // «إنشاء ملصق» من زر الإدارة في الحالة الفاضية.
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    final createAction =
        find.byKey(const ValueKey<String>('sticker_create_empty_action'));
    expect(createAction, findsOneWidget);

    // وزرار الاستيراد اللي كان موجود لسه شغال وبيوصل للاستيراد.
    //
    // زرار الاستيراد في الحالة الفاضية تحت حد اللوحة (الحالة الفاضية أطول
    // من مساحة اللوحة وبتسكرول جوّاها) — ده سلوك موجود قبل التغيير ده
    // بالظبط، فبنعمل اللي المستخدم بيعمله: ننزل له.
    final importButton =
        find.byKey(const ValueKey<String>('sticker_import_button'));
    expect(importButton, findsOneWidget);
    await tester.tap(importButton);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(importService.picked, 1,
        reason: 'زرار الاستيراد في الحالة الفاضية لازم يفضل موصول');

    // ومسار الإنشاء من الحالة الفاضية بيفتح المحرّر.
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    // التمرير لزرار الاستيراد (تحت في اللوحة) بيبعّد زرار الإنشاء بره
    // الشاشة، والضغط عليه ساعتها بيرمي. بنرجّعه للعرض الأول.
    await tester.ensureVisible(createAction);
    await tester.pump();
    await tester.tap(createAction);
    await tester.runAsync(() async {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StickerEditorScreen), findsOneWidget);
  });

  testWidgets(
      'على الويب مفيش بلاطة إنشاء ولا زرار إنشاء (لا في الشبكة ولا في شاشة الفشل)',
      (tester) async {
    final populated = _FakeStore(<StickerPack>[_myPack]);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: populated,
        recentStore: RecentStickersStore(),
        sink: _FakeSink(populated),
        ownerId: 'u1',
        webOverride: true,
      ),
    );
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('pack_tab_pack-a')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey<String>('sticker_create_tile')),
        findsNothing);
    // الشبكة نفسها شغالة — البلاطة بس هي اللي اتشالت.
    expect(
        find.byKey(const ValueKey<String>('sticker_tile_a1')), findsOneWidget);

    // والحالة الفاضية على الويب كمان من غير زرار إنشاء.
    await tester.pumpWidget(const SizedBox.shrink());
    final empty = _FakeStore()..fail = true;
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: empty,
        recentStore: RecentStickersStore(),
        sink: _FakeSink(empty),
        ownerId: 'u1',
        webOverride: true,
      ),
    );
    await openSheet(tester);
    expect(find.text('مفيش ملصقات لسه'), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey<String>('sticker_panel_manage')));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.byKey(const ValueKey<String>('sticker_create_empty_action')),
        findsNothing);
  });

  testWidgets('البحث بيشيل البلاطة والنتايج تفضل ملصقات بس', (tester) async {
    final store = _FakeStore(<StickerPack>[
      const StickerPack(id: 'pack-a', name: 'حزمة أ', stickers: <StickerItem>[
        StickerItem(id: 'a1', path: _assetSticker),
        StickerItem(id: 'dog-9', path: _assetSticker, emojis: '🐶'),
      ]),
    ]);
    await _loadWebp(tester);
    await host(
      tester,
      (_) => StickerPickerSheet(
        store: store,
        recentStore: RecentStickersStore(),
        sink: _FakeSink(store),
        ownerId: 'u1',
      ),
    );
    await openSheet(tester);
    expect(find.byKey(const ValueKey<String>('sticker_create_tile')),
        findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('sticker_search_open')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.enterText(
      find.byKey(const ValueKey<String>('sticker_search_field')),
      'dog',
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.byKey(const ValueKey<String>('sticker_tile_dog-9')),
        findsOneWidget);
    expect(
        find.byKey(const ValueKey<String>('sticker_create_tile')), findsNothing,
        reason: 'نتايج البحث ملصقات بس، مش مكان إضافة');
  });

  group('رندر', () {
    Future<void> shoot(WidgetTester tester, String name, Widget sheet) async {
      await host(tester, (_) => sheet);
      await openSheet(tester);
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/$name.png'),
      );
    }

    testWidgets('مستخدم جديد: صفر حزم مستخدم (نجحت القراءة)', (tester) async {
      final store = _FakeStore();
      await shoot(
        tester,
        'sticker_create_tile_new_user',
        StickerPickerSheet(
          store: store,
          recentStore: RecentStickersStore(),
          sink: _FakeSink(store),
          ownerId: 'u1',
        ),
      );
    });

    testWidgets('مستخدم عنده حزمة واحدة وفيها ملصق', (tester) async {
      final store = _FakeStore(<StickerPack>[_myPack]);
      await shoot(
        tester,
        'sticker_create_tile_populated',
        StickerPickerSheet(
          store: store,
          recentStore: RecentStickersStore(),
          sink: _FakeSink(store),
          ownerId: 'u1',
        ),
      );
    });

    testWidgets('فشل قراءة الحزم (شاشة الخطأ) وفيها طريق الإنشاء',
        (tester) async {
      final store = _FakeStore()..fail = true;
      await shoot(
        tester,
        'sticker_create_tile_fetch_error',
        StickerPickerSheet(
          store: store,
          recentStore: RecentStickersStore(),
          sink: _FakeSink(store),
          ownerId: 'u1',
        ),
      );
    });
  });
}
