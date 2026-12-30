// اسم حزمة الملصقات ممكن يبقى لاتيني أو مختلط. في واجهة عربية من غير عزل
// بيتقلب ترتيبه («My Pack 2026» بيقفز الرقم لقدام السطر)، وده بيبان كاسم
// بايظ. محرفا العزل (U+2066/U+2069) هما اللي بيمنعوا ده.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/ltr_text.dart';

void main() {
  testWidgets('LtrText بيلف النص بمحرفَي العزل', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: LtrText('My Pack 2026')),
    ));

    final Text rendered = tester.widget<Text>(find.byType(Text));
    expect(rendered.data, contains('\u2066'), reason: 'بداية العزل ناقصة');
    expect(rendered.data, contains('\u2069'), reason: 'نهاية العزل ناقصة');
    expect(rendered.data, contains('My Pack 2026'),
        reason: 'الاسم نفسه لازم يفضل زي ما هو');
  });

  test('اسم الحزمة بيتعزل لما فيه لاتيني، وبيفضل Text عادي للعربي', () {
    // فحص على المصدر: لو حد رجّع `title: Text(pack.name)` على طول، العزل
    // بيضيع والاسم بيتقلب. ولو شال الشرط، الأسماء العربية هتتغيّر من غير
    // داعي. التست بيمسك الاتنين.
    final String source = File(
      'lib/features/chat/sticker_picker_sheet.dart',
    ).readAsStringSync();

    expect(source.contains('title: Text(pack.name)'), isFalse,
        reason: 'اسم الحزمة لازم يعدّي على الشرط مش Text على طول');
    expect(source.contains('_packNameNeedsIsolation(pack.name)'), isTrue,
        reason: 'العزل لازم يكون مشروط باللاتيني/الأرقام');
    expect(source.contains('? LtrText(pack.name)'), isTrue,
        reason: 'الفرع اللي فيه لاتيني لازم يعزل');
  });
}
