// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
// عطل ٢٥٣: عارض «حالتي» بيفتح على نسخة قديمة من القايمة — حالتين بس
// (شريط التقدم بقسمين) بدل الأربع حالات اللي في السيرفر، فمفيش تنقّل
// لآخر الحالات.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

const AppUser _me = AppUser(
  id: 'me',
  username: 'abdullah',
  displayName: 'عبدالله',
  onboarded: true,
);

StatusFeed _myStatuses(int count) {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      for (int i = 0; i < count; i++)
        StatusItem(
          id: 's$i',
          userId: _me.id,
          kind: 'text',
          text: 'حالة ${i + 1}',
          createdAt: now.subtract(Duration(minutes: 30 - i * 5)),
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('«حالتي» بيفتح بكل الحالات اللي في السيرفر دلوقتي',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // الشريط اتبنى وفي السيرفر حالتين بس.
    final repo = FakeStatusRepository(feed: _myStatuses(2));
    await tester.pumpWidget(_app(StatusTray(repository: repo, me: _me)));
    await tester.pumpAndSettle();
    expect(find.text('حالتي'), findsOneWidget);

    // اتنشرت حالتين كمان (من صفحة التحديثات أو جهاز تاني).
    repo.setFeed(_myStatuses(4));

    await tester.tap(find.text('حالتي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.byType(StatusViewerScreen), findsOneWidget);
    // بيفتح على الأقدم (حالة ١).
    expect(find.text('حالة 1'), findsOneWidget);

    // تنقّل لقدام: تلات دوسات على تلت الشاشة الشمال = آخر حالة.
    final double w = tester.view.physicalSize.width;
    final double h = tester.view.physicalSize.height;
    for (int i = 0; i < 3; i++) {
      await tester.tapAt(Offset(w * 0.15, h * 0.4));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
    }

    expect(find.text('حالة 4'), findsOneWidget,
        reason: 'العارض لازم يعرض الأربع حالات، مش النسخة القديمة (٢)');
    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'العارض ما يقفلش قبل آخر حالة');
  });
}
