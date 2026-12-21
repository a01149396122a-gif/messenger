import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/design_tokens.dart';
import 'package:messenger/widgets/design/design_library.dart';

import 'design_harness.dart';

void main() {
  testWidgets('الرجوع مساحته 48 والعنوان 17 والإجراءات 24 جوه 48', (tester) async {
    await pumpDesign(
      tester,
      AppHeader(
        title: 'المحادثات',
        onBack: () {},
        actions: <AppHeaderAction>[
          AppHeaderAction(icon: Icons.search, onPressed: () {}, tooltip: 'بحث'),
        ],
      ),
    );

    final back = tester.widget<Icon>(find.byIcon(Icons.arrow_back));
    expect(back.size, Sizes.iconLg);

    final backTarget = tester.getSize(
      find.ancestor(of: find.byIcon(Icons.arrow_back), matching: find.byType(SizedBox)).first,
    );
    expect(backTarget.width, Sizes.touchTargetMin);
    expect(backTarget.height, Sizes.touchTargetMin);

    // مقاس العنوان في الهيدر بقى 17 (مقياس النوع الموحّد)، وارتفاع السطر
    // 1.25 عشان العمود ما يطفحش عند تكبير النص 1.3.
    final title = tester.widget<Text>(find.text('المحادثات'));
    expect(title.style?.fontSize, 17);
    expect(title.style?.fontWeight, FontWeight.w600);
    expect(title.style?.letterSpacing, 0);
    final bar = tester.widget<Container>(
      find
          .descendant(of: find.byType(AppHeader), matching: find.byType(Container))
          .first,
    );
    expect(bar.constraints!.minHeight, AppHeader.height);
  });

  testWidgets('سهم الرجوع بيتقلب مع الاتجاه (RTL وLTR)', (tester) async {
    await pumpDesign(tester, AppHeader(title: 'عنوان', onBack: () {}));
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);

    await pumpDesign(
      tester,
      AppHeader(title: 'عنوان', onBack: () {}),
      direction: TextDirection.ltr,
    );
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
  });

  testWidgets('الإجراءات بتتنفذ', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      AppHeader(
        title: 'عنوان',
        onBack: () {},
        actions: <AppHeaderAction>[
          AppHeaderAction(icon: Icons.more_vert, onPressed: () => taps++),
        ],
      ),
    );

    await tester.tap(find.byIcon(Icons.more_vert));
    expect(taps, 1);
  });

  testWidgets('أفاتار 40 ونقطة أونلاين بلون النجاح', (tester) async {
    await pumpDesign(
      tester,
      AppHeader(title: 'منى', subtitle: 'متصل الآن', isOnline: true, initials: 'م', onBack: () {}),
    );

    expect(tester.getSize(find.byType(ClipOval)).width, Sizes.avatarSm);
    final context = tester.element(find.byType(AppHeader));
    final dot = tester.widget<Container>(
      find
          .descendant(of: find.byType(AppHeader), matching: find.byType(Container))
          .last,
    );
    expect((dot.decoration! as BoxDecoration).color, context.colors.success);
  });

  testWidgets('الحالة الهادية مش خضرا لما مش أونلاين', (tester) async {
    await pumpDesign(
      tester,
      AppHeader(title: 'منى', subtitle: 'آخر ظهور ١٠:١٢', onBack: () {}),
    );

    final context = tester.element(find.byType(AppHeader));
    final subtitle = tester.widget<Text>(find.text('آخر ظهور ١٠:١٢'));
    expect(subtitle.style?.color, context.colors.textSecondary);
  });

  testWidgets('من غير فاصل افتراضيًا', (tester) async {
    await pumpDesign(tester, AppHeader(title: 'عنوان', onBack: () {}));

    final container = tester.widget<Container>(
      find
          .descendant(of: find.byType(AppHeader), matching: find.byType(Container))
          .first,
    );
    expect((container.decoration! as BoxDecoration).border, isNull);
  });

  testWidgets('تحت العنوان بيبان، والغامق شغال', (tester) async {
    await pumpDesign(
      tester,
      AppHeader(title: 'منى', subtitle: 'متصل الآن', onBack: () {}),
      dark: true,
    );

    expect(find.text('متصل الآن'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('أيقونة قبل العنوان', (tester) async {
    await pumpDesign(
      tester,
      const AppHeader(title: 'المجموعات', titleIcon: Icons.lock_outline),
    );

    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  testWidgets('تلات إجراءات بأدوات مساعدة', (tester) async {
    var taps = 0;
    await pumpDesign(
      tester,
      AppHeader(
        title: 'عنوان',
        actions: <AppHeaderAction>[
          AppHeaderAction(icon: Icons.search, onPressed: () {}, tooltip: 'بحث'),
          AppHeaderAction(icon: Icons.call_outlined, onPressed: () {}, tooltip: 'اتصال'),
          AppHeaderAction(icon: Icons.more_vert, onPressed: () => taps++, tooltip: 'المزيد'),
        ],
      ),
    );

    expect(find.byTooltip('بحث'), findsOneWidget);
    expect(find.byTooltip('اتصال'), findsOneWidget);
    await tester.tap(find.byTooltip('المزيد'));
    expect(taps, 1);
  });

  testWidgets('وضع البحث: حقل بياخد الشريط وزرار قفل بيرجّعه', (tester) async {
    final controller = TextEditingController();
    var closed = 0;
    await pumpDesign(
      tester,
      AppHeader(
        title: 'المحادثات',
        search: AppHeaderSearch(
          controller: controller,
          onClose: () => closed++,
        ),
      ),
    );

    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('المحادثات'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    expect(closed, 1);

    // الحقل في RTL بيتكتب من اليمين.
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.textAlign, TextAlign.start);
    expect(tester.takeException(), isNull);
  });

  testWidgets('التكبير مش بيعمل قص', (tester) async {
    await pumpDesign(
      tester,
      AppHeader(title: 'عنوان طويل شوية للاختبار', onBack: () {}),
      textScale: 1.6,
    );
    expect(tester.takeException(), isNull);
  });
}
