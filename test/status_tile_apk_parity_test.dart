// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// أرقام خانة الحالة من APK واتساب 2.26.49.1:
/// `@id/status_tile_layout` في `res/layout/APKTOOL_RENAMED_0x7f0e014e.xml`
///   layout_width  = @dimen 0x7f0710a6 = 90dp
///   layout_height = @dimen 0x7f0710a2 = 160dp
///   marginEnd     = @dimen 0x7f070fe8 = 6dp
/// والاسم جوه الخانة `@id/contact_name` بـ`maxLines="2"` و`ellipsize="end"`.
///
/// الشريط اللي في قائمة المحادثات مش layout في الـAPK (كود)، فالمقاس
/// المأخوذ من الـAPK هو مقاس الخانة نفسها — وهي الخانة اللي إحنا بنرسمها.
///
/// **استثناء واحد بقرار من صاحب التطبيق (٢٠٢٦-١٢-٢٧):** الارتفاع. الـ160dp
/// بتاعة الـAPK فيها ~٧١dp فراغ ميت تحت الدايرة (المحتوى الحقيقي ٩٤:
/// حلقة ٥٦ + فراغ ٦ + الاسم سطرين)، والشريط كان بياكل ١٨٠dp من قايمة
/// المحادثات. اتقصّر لـ٩٦dp (الشريط ١١٦). العرض والهامش لسه زي الـAPK
/// بالظبط، والاسم لسه سطرين.

const _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: StatusTray(repository: FakeStatusRepository(), me: _me),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('عرض خانة الحالة 90dp زي status_tile_layout', (tester) async {
    await _pump(tester);
    final tile = tester.getSize(
      find
          .ancestor(
            of: find.text('إضافة حالة'),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(tile.width, 90);
  });

  testWidgets('ارتفاع خانة الحالة 96dp (مقصوصة بقرار صاحب التطبيق)',
      (tester) async {
    await _pump(tester);
    final tile = tester.getSize(
      find
          .ancestor(
            of: find.text('إضافة حالة'),
            matching: find.byType(SizedBox),
          )
          .first,
    );
    // الـAPK بيقول 160dp، بس ٧١dp منها فراغ ميت. المقاس المعتمد بقى ٩٦
    // (محتوى الخانة ٩٤ + ٢ سماحية). شوف الكومنت فوق الملف.
    expect(tile.height, 96);
  });

  testWidgets('اسم الحالة مسموح له سطرين زي @id/contact_name', (tester) async {
    await _pump(tester);
    final label = tester.widget<Text>(find.text('إضافة حالة'));
    expect(label.maxLines, 2);
  });
}
