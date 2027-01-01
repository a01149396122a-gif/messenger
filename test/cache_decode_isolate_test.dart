// أداء: فك نص الكاش الكبير بيتنفّذ في isolate (مش على الـUI thread)،
// وميزانية الفك في الفريم بقت ٢ مللي بدل ٨ (٩٦% من إطار ١٢٠Hz).
//
// ملاحظة مهمة: `compute` بيرد على الـevent loop الحقيقي، والـ`testWidgets`
// بتمشي على ساعة وهمية — فالفك بيتحوّل للمسار المتزامن في التستات
// (`LocalMessageStore.debugInlineDecode`). الـisolate الحقيقي بيتغطّى تحت
// بـ`tester.runAsync`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/local_message_store.dart';

String _bigRaw() {
  final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[
    for (int i = 0; i < 1200; i++)
      <String, dynamic>{'id': 'm$i', 'seq': i, 'content': 'رسالة رقم $i'},
  ];
  return jsonEncode(rows);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('في التست: الفك متزامن (compute معلّق تحت الساعة الوهمية)', () async {
    final String raw = _bigRaw();
    expect(raw.length, greaterThan(LocalMessageStore.inlineDecodeBytes));
    expect(LocalMessageStore.debugInlineDecode, isTrue);

    final List<Object?>? items = await LocalMessageStore.decodeItemsAsync(raw);
    expect(items, isNotNull);
    expect(items!.length, LocalMessageStore.decodeItems(raw)!.length);
  });

  testWidgets('الإنتاج: نص كبير بيتفك في isolate ويرجّع نفس العناصر',
      (WidgetTester tester) async {
    final String raw = _bigRaw();
    final List<Object?>? expected = LocalMessageStore.decodeItems(raw);

    final bool previous = LocalMessageStore.debugInlineDecode;
    LocalMessageStore.debugInlineDecode = false;
    addTearDown(() => LocalMessageStore.debugInlineDecode = previous);

    // runAsync: بنسيب الـevent loop الحقيقي يشتغل عشان الـisolate يرد.
    final List<Object?>? items = await tester.runAsync<List<Object?>?>(
      () => LocalMessageStore.decodeItemsAsync(raw),
    );

    expect(items, isNotNull);
    expect(items!.length, expected!.length);
    expect(items.first, expected.first);
  });

  test('فتح الشات بيفك الكاش بـdecodeItemsAsync وميزانية الفريم ٢ مللي', () {
    // فك الكاش اتنقل لمسار إقلاع الشات (`chat_boot.dart`) بدل ما يفضل جوه
    // الودجت — التست بقى بيقيس الملف اللي بيملك الفك فعلًا، وبيتأكد إن
    // `chat_screen.dart` نفسه مابيعملش فك متزامن للنص كله.
    final String boot =
        File('lib/features/chat/chat_boot.dart').readAsStringSync();
    expect(
      boot.contains('await LocalMessageStore.decodeItemsAsync(raw)'),
      isTrue,
      reason: 'إقلاع الشات رجع يفك نص الكاش على الـUI thread',
    );
    final String source =
        File('lib/features/chat/chat_screen.dart').readAsStringSync();
    expect(
      source.contains('decodeItems('),
      isFalse,
      reason: 'الشاشة بقت بتفك عنصر عنصر بميزانية، مش النص كله مرة واحدة',
    );
    expect(
      source.contains('_cacheDecodeBudgetMs = 8'),
      isFalse,
      reason: 'ميزانية الفك ٨ مللي = ٩٦% من إطار ١٢٠Hz',
    );
    expect(source.contains('_cacheDecodeBudgetMs = 2'), isTrue);
  });
}
