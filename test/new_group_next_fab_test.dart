// عيب مطابقة واتساب (بند ٢ من مراجعة ٣١ ديسمبر): زرار «التالي» كان شريط
// عريض بعرض الشاشة. واتساب أندرويد بيستخدم دايرة خضرا في ركن الشاشة،
// وعدد المختارين جوّاها، ومعطّلة رمادي قبل أي اختيار.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/contact_match_service.dart';
import 'package:messenger/features/chat/new_group_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_repository.dart';

const List<ContactMatch> _contacts = <ContactMatch>[
  ContactMatch(
      userId: 'u-sara', username: 'sara', displayName: 'سارة', contactName: 'سارة'),
  ContactMatch(
      userId: 'u-omar', username: 'omar', displayName: 'عمر', contactName: 'عمر'),
];

Future<void> _pump(WidgetTester tester) async {
  final repo = FakeRepository();
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: NewGroupScreen(
      repository: repo,
      me: repo.me,
      contactsLoader: (_) async => _contacts,
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('زرار التالي دايرة في الركن بعدد المختارين', (WidgetTester tester) async {
    await _pump(tester);
    final Finder fab = find.byKey(const Key('new-group-next'));
    expect(fab, findsOneWidget);

    final Size size = tester.getSize(fab);
    expect(size.width, closeTo(size.height, 0.5),
        reason: 'الزرار مش دايرة: ${size.width}×${size.height}');
    expect(size.width, lessThanOrEqualTo(72),
        reason: 'الزرار عريض ${size.width} — ده شريط مش دايرة');

    // الرقم جوّه الدايرة.
    expect(find.descendant(of: fab, matching: find.text('0')), findsOneWidget);

    // في الركن: تحت، وعلى طرف الشاشة (RTL = الشمال).
    final Rect rect = tester.getRect(fab);
    expect(rect.bottom, greaterThan(915 - 120), reason: 'الزرار مش تحت');
    expect(rect.left, lessThan(80), reason: 'الزرار مش في الطرف في RTL');
  });

  testWidgets('معطّل قبل الاختيار وبيتفعّل بعد أول اختيار', (WidgetTester tester) async {
    await _pump(tester);
    final Finder fab = find.byKey(const Key('new-group-next'));
    InkWell ink() => tester.widget<InkWell>(fab);

    expect(ink().onTap, isNull, reason: 'الزرار شغال من غير اختيار');

    await tester.tap(find.text('سارة'));
    await tester.pumpAndSettle();

    expect(ink().onTap, isNotNull, reason: 'الزرار لسه مقفول بعد الاختيار');
    expect(find.descendant(of: fab, matching: find.text('1')), findsOneWidget,
        reason: 'العدد جوّه الدايرة مااتحدّثش');
  });
}
