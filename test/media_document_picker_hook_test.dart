import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';

/// منتقي المستندات (`FilePicker`) native على أندرويد وسطح المكتب، فمفيش
/// أتمتة توصله. الخطّاف `debugDocumentPicker` بيرجّع `PlatformFile` خام —
/// نفس اللي المنتقي بيرجّعه — والمسار الحقيقي بيكمّل بعده: النوع من
/// الامتداد أو من البايتات، الاسم النضيف، وفحص الحجم.
///
/// flutter test test/media_document_picker_hook_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('doc_hook');
  });

  tearDown(() {
    MediaService.debugDocumentPicker = null;
    if (temp.existsSync()) temp.deleteSync(recursive: true);
  });

  test('ملف PDF محقون: المسار الحقيقي بيقرا النوع والحجم من الملف', () async {
    final File pdf = File('${temp.path}/contract.pdf')
      ..writeAsBytesSync(List<int>.filled(2048, 0x41));
    bool? seenMultiple;

    MediaService.debugDocumentPicker = (bool multiple) async {
      seenMultiple = multiple;
      return <PlatformFile>[
        PlatformFile(
          name: 'contract.pdf',
          path: pdf.path,
          size: pdf.lengthSync(),
        ),
      ];
    };

    final List<PickedMedia> picked =
        await MediaService.instance.pickFiles(multiple: false);

    expect(picked, hasLength(1));
    // النوع من الامتداد، والحجم من الملف نفسه (مش من اللي المنتقي بيقوله).
    expect(picked.single.mime, 'application/pdf');
    expect(picked.single.size, 2048);
    expect(picked.single.name, 'contract.pdf');
    expect(picked.single.localFile?.path, pdf.path);
    expect(seenMultiple, isFalse);
  });

  test('اسم من غير امتداد: النوع بيتشم من البايتات والاسم بياخد الامتداد',
      () async {
    // PNG حقيقي (توقيع ٨ بايت + IHDR) باسم من غير امتداد — الحالة اللي
    // مدير الملفات بيرجّعها.
    final File nameless = File('${temp.path}/report')
      ..writeAsBytesSync(<int>[
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
        0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
        0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89,
      ]);

    MediaService.debugDocumentPicker = (bool multiple) async => <PlatformFile>[
          PlatformFile(
            name: 'report',
            path: nameless.path,
            size: nameless.lengthSync(),
          ),
        ];

    final List<PickedMedia> picked = await MediaService.instance.pickFiles();

    expect(picked, hasLength(1));
    expect(picked.single.mime, 'image/png');
    expect(picked.single.name, 'report.png');
    expect(picked.single.isImage, isTrue);
  });

  test('من غير الحقن المسار بيفضل على المنتقي الحقيقي', () {
    expect(MediaService.debugDocumentPicker, isNull);
  });
}
