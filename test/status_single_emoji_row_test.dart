// عارض الحالة: **صف إمبوجي واحد بس**.
//
// كان فيه صف تاني بيظهر لما حقل الرد يتفوّس، ودوسة الإمبوجي فيه كانت
// بتبعت رسالة شات بدل ما تسجّل تفاعل — نفس الإمبوجي بيعمل حاجتين مختلفين
// حسب هو في أنهي صف. التست بيثبت إن كل إمبوجي بيتعرض مرة واحدة، وإن
// ده بيفضل صح بعد ما حقل الرد ياخد الفوكس.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 20, 18);

  Future<void> openViewer(WidgetTester tester, FakeStatusRepository repo) async {
    final List<StatusGroup> groups = <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('b', 'باسم'),
        items: <StatusItem>[
          fakeTextStatus(
            id: 'b1',
            userId: 'b',
            text: 'الأولى',
            createdAt: now.subtract(const Duration(hours: 2)),
          ),
        ],
        seenIds: <String>{},
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Scaffold(
        body: Builder(
          builder: (BuildContext context) => Center(
            child: ElevatedButton(
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => StatusViewerScreen(
                    groups: groups,
                    initialGroup: 0,
                    repository: repo,
                    meId: 'me',
                    now: () => now,
                    textDuration: const Duration(seconds: 5),
                    imageDuration: const Duration(seconds: 5),
                  ),
                ));
              },
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pump();
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('كل إمبوجي بيتعرض مرة واحدة على الشاشة', (WidgetTester tester) async {
    final FakeStatusRepository repo = FakeStatusRepository();
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await openViewer(tester, repo);

    for (final String emoji in statusReactionEmojis) {
      expect(find.text(emoji), findsOneWidget,
          reason: '«$emoji» ظاهر أكتر من مرة — ده الصف التاني المكرر');
    }

    // فوكس حقل الرد: ده اللي كان بيطلّع الصف التاني.
    final Finder field = find.byType(TextField);
    if (field.evaluate().isNotEmpty) {
      await tester.tap(field.first);
      await tester.pump();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      for (final String emoji in statusReactionEmojis) {
        expect(find.text(emoji), findsOneWidget,
            reason: '«$emoji» اتكرر بعد فوكس حقل الرد');
      }
    }
  });
}
