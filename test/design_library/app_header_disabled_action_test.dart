import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/design/widgets/design_library.dart';

import 'design_harness.dart';

/// زرار الهيدر المعطّل: وضع التحديد المتعدد وانت لسه ما اخترتش رسالة.
///
/// قبل كده «نسخ/حفظ/حذف» كانوا بنفس الشكل عند ٠ وعند ٢، والضغط عليهم كان
/// بيرجع بتوست أو ما يعملش حاجة — من غير ما يبان إنهم مش جاهزين.
void main() {
  testWidgets('الزرار المعطّل مابيبعتش نداء وبيبان باهت', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      AppHeader(
        title: 'المحادثة',
        actions: <AppHeaderAction>[
          AppHeaderAction(
            icon: Icons.copy_all_outlined,
            tooltip: 'نسخ',
            enabled: false,
            onPressed: () => taps++,
          ),
        ],
      ),
    );

    await tester.tap(find.byIcon(Icons.copy_all_outlined));
    await tester.pump();

    expect(taps, 0, reason: 'الزرار المعطّل ما بينفّذش حاجة');

    final icon = tester.widget<Icon>(find.byIcon(Icons.copy_all_outlined));
    expect(
      icon.color!.a,
      lessThan(1),
      reason: 'المعطّل لازم يبان باهت مش زي الشغّال',
    );
  });

  testWidgets('نفس الزرار شغّال لما يبقى فيه تحديد', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      AppHeader(
        title: '٢ محدد',
        actions: <AppHeaderAction>[
          AppHeaderAction(
            icon: Icons.copy_all_outlined,
            tooltip: 'نسخ',
            onPressed: () => taps++,
          ),
        ],
      ),
    );

    await tester.tap(find.byIcon(Icons.copy_all_outlined));
    await tester.pump();

    expect(taps, 1);
    final icon = tester.widget<Icon>(find.byIcon(Icons.copy_all_outlined));
    expect(icon.color!.a, 1);
  });
}
