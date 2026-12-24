import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_pack_sink.dart';
import 'package:messenger/data/sticker_store.dart';
import 'package:messenger/features/chat/sticker_editor_screen.dart';
import 'package:messenger/features/chat/sticker_picker_sheet.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// «إنشاء ملصق»: القص والحفظ لازم يوصلوا ملصق حقيقي في حزمة «ملصقاتي»،
/// والحزمة دي هي نفسها اللي شيت الملصقات بيقرا منها — مش عرض في المحرّر بس.
class _FakeSink implements StickerPackSink {
  final List<String> calls = <String>[];
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
  Uint8List? stickerBytes;
  String? contentType;
  String? attachedUser;
  String packId = 'pack-1';
  bool failUpload = false;

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    calls.add('createPack:$ownerId:$name');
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
    calls.add('upload:$path');
    if (failUpload) throw StateError('upload failed');
    stickerBytes = bytes;
    this.contentType = contentType;
  }

  @override
  Future<void> insertStickers({
    required List<Map<String, dynamic>> rows,
  }) async {
    calls.add('insert:${rows.length}');
    this.rows.addAll(rows);
  }

  @override
  Future<void> attachPack({
    required String userId,
    required String packId,
  }) async {
    calls.add('attach:$userId:$packId');
    attachedUser = userId;
  }

  @override
  Future<void> deletePack({required String packId}) async {
    calls.add('deletePack');
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {}
}

class _FakeStore extends StickerStore {
  _FakeStore(this.packs);

  List<StickerPack> packs;

  @override
  Future<List<StickerPack>> installedPacks() async => packs;

  @override
  Future<List<String>> favoriteStickerIds() async => <String>[];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('إنشاء ملصق من صورة بيحفظ في «ملصقاتي» والملصق 512×512',
      (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _FakeSink sink = _FakeSink();
    final _FakeStore store = _FakeStore(<StickerPack>[]);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () {
              Navigator.of(context).push<CreatedSticker>(
                MaterialPageRoute<CreatedSticker>(
                  builder: (_) => StickerEditorScreen(
                    image: File('test/fixtures/pink.png'),
                    sink: sink,
                    ownerId: 'u1',
                    store: store,
                  ),
                ),
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    // فك ترميز الصورة عمل حقيقي: الضغط والانتظار جوه runAsync.
    await tester.runAsync(() async {
      await tester.tap(find.text('افتح'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('إنشاء ملصق'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();

    expect(sink.calls, contains('createPack:u1:ملصقاتي'));
    expect(sink.rows, hasLength(1));
    expect(sink.rows.single['pack_id'], 'pack-1');
    expect(sink.rows.single['path'], startsWith('u1/pack-1/'));
    expect(sink.attachedUser, 'u1');
    expect(sink.contentType, 'image/png');
    // المحرّر بيتقفل بعد الحفظ (القيمة الراجعة بتتستخدم في توست العارض).
    expect(find.byKey(const ValueKey<String>('sticker-save')), findsNothing);

    await tester.runAsync(() async {
      final ui.Codec codec = await ui.instantiateImageCodec(sink.stickerBytes!);
      final ui.FrameInfo frame = await codec.getNextFrame();
      expect(frame.image.width, StickerEditorScreen.outputSize);
      expect(frame.image.height, StickerEditorScreen.outputSize);
    });
  });

  testWidgets('فشل الرفع بيشيل الحزمة الجديدة وما بيسيبش ملصق', (tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _FakeSink sink = _FakeSink()..failUpload = true;
    final _FakeStore store = _FakeStore(<StickerPack>[]);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => TextButton(
            onPressed: () {
              Navigator.of(context).push<CreatedSticker>(
                MaterialPageRoute<CreatedSticker>(
                  builder: (_) => StickerEditorScreen(
                    image: File('test/fixtures/pink.png'),
                    sink: sink,
                    ownerId: 'u1',
                    store: store,
                  ),
                ),
              );
            },
            child: const Text('افتح'),
          ),
        ),
      ),
    ));

    await tester.runAsync(() async {
      await tester.tap(find.text('افتح'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const ValueKey<String>('sticker-save')));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // الحزمة اتعملت في النداء ده والملصق فشل: بتتشال، ومفيش صف ملصق.
    expect(sink.calls, contains('createPack:u1:ملصقاتي'));
    expect(sink.calls, contains('deletePack'));
    expect(sink.calls, isNot(contains('insert:1')));
    expect(sink.rows, isEmpty);
    expect(sink.attachedUser, isNull);
    expect(find.text('مقدرناش نحفظ الملصق. جرّب تاني.'), findsOneWidget);
  });

  testWidgets('الحزمة اللي اتحفظت بيلاقيها شيت الملصقات', (tester) async {
    final StickerPack pack = StickerPack(
      id: 'pack-1',
      name: 'ملصقاتي',
      stickers: const <StickerItem>[
        StickerItem(id: 's1', path: 'u1/pack-1/1.png'),
      ],
    );
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: StickerPickerSheet(store: _FakeStore(<StickerPack>[pack]))),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // أسماء الحزم بتظهر في tooltip برّة الحزمة (التاب نفسه صورة).
    expect(find.byTooltip('ملصقاتي', skipOffstage: false), findsWidgets);
  });
}
