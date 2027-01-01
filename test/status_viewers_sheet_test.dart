import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewers_sheet.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  testWidgets('شيت المشاهدين بيطلب القايمة مرة واحدة مهما اتعاد رسمه',
      (tester) async {
    final repo = FakeStatusRepository()
      ..viewersByStatus['s1'] = <StatusViewer>[
        StatusViewer(
          userId: 'u1',
          displayName: 'سارة',
          viewedAt: DateTime(2026, 12, 21, 10),
        ),
      ];

    late StateSetter rebuild;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              rebuild = setState;
              return StatusViewersSheet(
                repository: repo,
                statusId: 's1',
                now: () => DateTime(2026, 12, 21, 12),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repo.viewerCalls, 1);
    expect(find.text('سارة'), findsOneWidget);

    rebuild(() {});
    await tester.pump();
    rebuild(() {});
    await tester.pumpAndSettle();

    expect(repo.viewerCalls, 1);
    expect(find.text('سارة'), findsOneWidget);
  });

  testWidgets('المشاهدين مرتّبين الأحدث الأول', (tester) async {
    // القايمة بترتيب عشوائي من المصدر: الشاشة لازم ترتّبها بنفسها.
    final repo = FakeStatusRepository()
      ..viewersByStatus['s1'] = <StatusViewer>[
        StatusViewer(
          userId: 'u1',
          displayName: 'سارة',
          viewedAt: DateTime(2026, 12, 21, 10),
        ),
        StatusViewer(
          userId: 'u2',
          displayName: 'خالد',
          viewedAt: DateTime(2026, 12, 21, 12),
        ),
        StatusViewer(
          userId: 'u3',
          displayName: 'منى',
          viewedAt: DateTime(2026, 12, 21, 11),
        ),
      ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: StatusViewersSheet(
            repository: repo,
            statusId: 's1',
            now: () => DateTime(2026, 12, 21, 12),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // ١٢ (خالد) فوق ١١ (منى) فوق ١٠ (سارة).
    final double khaled = tester.getTopLeft(find.text('خالد')).dy;
    final double mona = tester.getTopLeft(find.text('منى')).dy;
    final double sara = tester.getTopLeft(find.text('سارة')).dy;
    expect(khaled, lessThan(mona));
    expect(mona, lessThan(sara));
  });
}
