// test-quality: widget-level — StatusTray مش مركّب في التطبيق (قرار N4). الاختبار بيغطي المكوّن نفسه، مش مدخل المستخدم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_ring.dart';
import 'package:messenger/features/status/status_tray.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// حلقة «حالتي» كانت صلبة دايمًا (قطاع واحد) حتى لو المستخدم ناشر خمس
/// حالات. الصح زي واتساب: قطاع لكل حالة.
const AppUser _me = AppUser(
    id: 'me', username: 'abdullah', displayName: 'عبدالله', onboarded: true);

StatusFeed _feed(int count) {
  final DateTime now = DateTime.now();
  return StatusFeed(
    items: <StatusItem>[
      for (var i = 0; i < count; i++)
        StatusItem(
          id: 's$i',
          userId: _me.id,
          kind: 'text',
          text: 'حالة $i',
          createdAt: now.subtract(Duration(minutes: 30 - i)),
          expiresAt: now.add(const Duration(hours: 23)),
        ),
    ],
    authors: <String, StatusAuthor>{
      _me.id: StatusAuthor(id: _me.id, displayName: _me.displayName),
    },
    mySeenIds: <String>{},
  );
}

Future<int> _mineSegments(WidgetTester tester, int count) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: Scaffold(
      body: StatusTray(
        repository: FakeStatusRepository(feed: _feed(count)),
        me: _me,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  // أول StatusRing في الشريط = «حالتي».
  final ring = tester.widgetList<StatusRing>(find.byType(StatusRing)).first;
  return ring.segmentCount;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('٣ حالات ⟹ الحلقة ٣ قطاعات', (WidgetTester tester) async {
    expect(await _mineSegments(tester, 3), 3);
  });

  testWidgets('حالة واحدة ⟹ قطاع واحد', (WidgetTester tester) async {
    expect(await _mineSegments(tester, 1), 1);
  });
}
