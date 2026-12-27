import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/sticker_import.dart';
import 'package:messenger/data/sticker_import_service.dart';
import 'package:messenger/features/chat/sticker_import_sheet.dart';

/// منتقي الملصقات من الجهاز (`FilePicker`) native، فمفيش أتمتة توصله.
/// الخطّافات هنا بتحقن الملفات من عند الاختيار، وباقي المسار (فحص البصمة،
/// النسخ، الرفع) بيتنفّذ زي ما هو.
///
/// flutter test test/sticker_picker_hook_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late File sticker;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('sticker_hook');
    sticker = File('${temp.path}/smile.webp')
      ..writeAsBytesSync(<int>[0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0]);
  });

  tearDown(() {
    StickerImportService.debugStickerPicker = null;
    debugWastickersPicker = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('حقن ملفات الملصقات بيعدّي من غير منتقي النظام', () async {
    StickerImportService.debugStickerPicker =
        () async => <StickerCandidate>[
              StickerCandidate(
                name: 'smile.webp',
                file: sticker,
                size: sticker.lengthSync(),
              ),
            ];

    final List<StickerCandidate>? picked =
        await StickerImportService().pickCandidates();

    expect(picked, hasLength(1));
    expect(picked!.single.name, 'smile.webp');
    expect(picked.single.file.path, sticker.path);
    expect(picked.single.size, sticker.lengthSync());
  });

  test('الإلغاء من الحقن بيرجع null زي إلغاء المستخدم', () async {
    StickerImportService.debugStickerPicker = () async => null;
    expect(await StickerImportService().pickCandidates(), isNull);
  });

  testWidgets('حقن ملف .wastickers: بيرجع الملف المحقون بالبايتات',
      (WidgetTester tester) async {
    final Uint8List bytes = Uint8List.fromList(<int>[1, 2, 3, 4, 5]);
    debugWastickersPicker = () async =>
        PickedWastickers(bytes: bytes, name: 'pack.wastickers');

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
