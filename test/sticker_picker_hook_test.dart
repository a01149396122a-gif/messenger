import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/features/chat/sticker_import_sheet.dart';

/// منتقي الملصقات من الجهاز (`FilePicker`) native، فمفيش أتمتة توصله.
/// الخطّافات بتحقن **نتيجة المنتقي الخام** (`FilePickerResult`) — مش
/// نتيجة جاهزة — والمسار الحقيقي بيكمّل عليها: الاسم، الحجم، فحص البصمة،
/// والنسخ.
///
/// flutter test test/sticker_picker_hook_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late File sticker;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sticker_hook');
    // رأس RIFF/WEBP حقيقي — البصمة اللي الاستيراد بيفحصها.
    sticker = File('${temp.path}/smile.webp')
      ..writeAsBytesSync(<int>[
        0x52, 0x49, 0x46, 0x46, // RIFF
        0x24, 0x00, 0x00, 0x00, // size
        0x57, 0x45, 0x42, 0x50, // WEBP
        0x56, 0x50, 0x38, 0x20, // VP8
      ]);
  });

  tearDown(() {
    StickerImportService.debugStickerPicker = null;
    debugWastickersPicker = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('حقن نتيجة منتقي خام: الاسم والحجم من المسار الحقيقي', () async {
    StickerImportService.debugStickerPicker = () async => FilePickerResult(
          <PlatformFile>[
            PlatformFile(
              name: 'smile.webp',
              path: sticker.path,
              size: sticker.lengthSync(),
            ),
          ],
        );

    final List<StickerCandidate>? picked =
        await StickerImportService().pickCandidates();

    expect(picked, hasLength(1));
    expect(picked!.single.name, 'smile.webp');
    expect(picked.single.file.path, sticker.path);
    expect(picked.single.size, sticker.lengthSync());
    // الفحص الحقيقي للبصمة: الملف اللي رجع من المسار هو اللي بيتقرا.
    expect(await picked.single.file.readAsBytes(),
        await sticker.readAsBytes());
  });

  test('الإلغاء من المنتقي بيرجع null زي إلغاء المستخدم', () async {
    StickerImportService.debugStickerPicker = () async => null;
    expect(await StickerImportService().pickCandidates(), isNull);
  });

  test('منتقي بيرجّع نتيجة فاضية: مفيش ملصقات', () async {
    StickerImportService.debugStickerPicker =
        () async => FilePickerResult(<PlatformFile>[]);
    expect(await StickerImportService().pickCandidates(), isNull);
  });

  testWidgets('حقن ملف .wastickers خام: البايتات بتتقرا والاسم من المنتقي',
      (WidgetTester tester) async {
    final Uint8List bytes = Uint8List.fromList(<int>[80, 75, 3, 4, 9, 9, 9]);
    debugWastickersPicker = () async => FilePickerResult(
          <PlatformFile>[
            PlatformFile(
              name: 'pack.wastickers',
              size: bytes.length,
              bytes: bytes,
            ),
          ],
        );

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox.shrink())),
    );
    final BuildContext context = tester.element(find.byType(Scaffold));

    final PickedWastickers? picked = await tester.runAsync<PickedWastickers?>(
      () => pickWastickersFile(context),
    );

    expect(picked, isNotNull);
    expect(picked!.name, 'pack.wastickers');
    expect(picked.bytes, bytes);
  });
}
