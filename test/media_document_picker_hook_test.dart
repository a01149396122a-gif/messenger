import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/media_service.dart';

/// منتقي المستندات (`FilePicker`) native على أندرويد وسطح المكتب، فمفيش
/// أتمتة توصله. الخطّاف `debugDocumentPicker` بيحقن الملف من عند الاختيار
/// وباقي المسار بيتنفّذ زي ما هو — من غيره البند كله كان «يتجرب بإيد
/// المستخدم».
///
/// flutter test test/media_document_picker_hook_test.dart
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    MediaService.debugDocumentPicker = null;
  });

  test('الحقن بيرجّع الملف من غير ما يفتح منتقي النظام', () async {
    bool? seenMultiple;
    MediaService.debugDocumentPicker = (bool multiple) async {
      seenMultiple = multiple;
      return <PickedMedia>[
        PickedMedia.fromBytes(
          bytes: Uint8List.fromList(<int>[1, 2, 3, 4]),
          name: 'contract.pdf',
          mime: 'application/pdf',
        ),
      ];
    };

    final List<PickedMedia> picked =
        await MediaService.instance.pickFiles(multiple: false);

    expect(picked, hasLength(1));
    expect(picked.single.name, 'contract.pdf');
    expect(picked.single.mime, 'application/pdf');
    expect(picked.single.size, 4);
    expect(seenMultiple, isFalse);
  });

  test('من غير الحقن المسار بيفضل على المنتقي الحقيقي', () {
    // مجرد تأكيد إن الخطّاف بيرجع null لما الاختبار ما بيحطّهوش — التستات
    // التانية بتعتمد على ده.
    expect(MediaService.debugDocumentPicker, isNull);
  });
}
