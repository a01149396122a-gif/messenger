// «حالتي» في تبويب التحديثات: الصف مكتوب عليه «اضغط عشان تشوف حالتك»،
// فلازم يفتح العارض — مش النشر. لو مفيش حالة، يفتح النشر (زي واتساب).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_page.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

StatusFeed _feedWithMyStatus() {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      StatusItem(
        id: 's1',
        userId: _me.id,
        kind: 'text',
        text: 'حالتي',
        createdAt: now.subtract(const Duration(minutes: 5)),
        expiresAt: now.add(const Duration(hours: 23)),
      ),
    ],
    authors: <String, StatusAuthor>{
      _me.id: StatusAuthor(id: _me.id, displayName: _me.displayName),
    },
    mySeenIds: <String>{},
  );
}

Widget _app(Widget home) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(body: home),
    );

Future<void> _tapMyRow(WidgetTester tester) async {
  final Finder row = find.text('حالتي');
  expect(row, findsWidgets, reason: 'صف «حالتي» مش موجود');
  await tester.tap(row.first, warnIfMissed: false);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('فيه حالة: دوسة الصف بتفتح العارض', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(StatusPage(
      me: _me,
      repository: FakeStatusRepository(feed: _feedWithMyStatus()),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // النص قبل الدوسة — بعد الدوسة العارض بيغطي الصفحة.
    expect(find.textContaining('تشوف حالتك'), findsWidgets,
        reason: 'فيه حالة: النص لازم يقول «تشوف»');

    await _tapMyRow(tester);

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'الصف مكتوب عليه «اضغط عشان تشوف حالتك» — لازم يفتح العارض');
  });

  testWidgets('مفيش حالة: دوسة الصف بتفتح النشر', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(StatusPage(
      me: _me,
      repository: FakeStatusRepository(),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('إضافة حالة'), findsWidgets,
        reason: 'مفيش حالة: النص لازم يقول «إضافة» مش «تشوف»');
    expect(find.textContaining('تشوف حالتك'), findsNothing,
        reason: 'مفيش حاجة تتعرض — النص مايقولش «تشوف»');

    await _tapMyRow(tester);

    expect(find.byType(StatusViewerScreen), findsNothing,
        reason: 'من غير حالة مفيش حاجة تتعرض — المفروض يفتح النشر');
  });

  testWidgets('فيه حالة: زرار + على الأفاتار بيفتح العارض كمان',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(720, 1400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(StatusPage(
      me: _me,
      repository: FakeStatusRepository(feed: _feedWithMyStatus()),
    )));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final Finder plus = find.byIcon(Icons.add);
    expect(plus, findsWidgets, reason: 'زرار + مش موجود');
    await tester.tap(plus.first, warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'زرار + جزء من نفس الصف — لازم يعمل نفس اللي الصف بيعمله');
  });
}
