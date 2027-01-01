import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// نص الحالة في العارض بيتكتب على التدرّج مباشرةً — من غير إطار مستطيل ولا
/// زوايا مرسومة. واتساب أندرويد ماعندهاش كارت حوالين نص الحالة، فالإطار
/// كان انحراف عن المرجع مش اختيار شكل.
void main() {
  final now = DateTime(2026, 12, 20, 18);

  Future<void> openViewer(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => StatusViewerScreen(
                      groups: <StatusGroup>[
                        StatusGroup(
                          author: fakeAuthor('b', 'باسم'),
                          items: <StatusItem>[
                            fakeTextStatus(
                              id: 'b1',
                              userId: 'b',
                              text: 'نص الحالة',
                              createdAt: now.subtract(const Duration(hours: 1)),
                            ),
                          ],
                          seenIds: const <String>{},
                        ),
                      ],
                      initialGroup: 0,
                      repository: FakeStatusRepository(),
                      meId: 'me',
                      now: () => now,
                      textDuration: const Duration(seconds: 30),
                    ),
                  ),
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('مفيش إطار حوالين نص الحالة', (tester) async {
    await openViewer(tester);
    expect(find.text('نص الحالة'), findsOneWidget);

    final bordered = <String>[];
    for (final widget in tester.widgetList(
      find.ancestor(
        of: find.text('نص الحالة'),
        matching: find.byType(Container),
      ),
    )) {
      final decoration = (widget as Container).decoration;
      if (decoration is BoxDecoration && decoration.border != null) {
        bordered.add('$decoration');
      }
    }
    expect(bordered, isEmpty);
  });

  testWidgets('مفيش زوايا مرسومة فوق النص', (tester) async {
    await openViewer(tester);
    final cornerPainters = tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .where(
          (paint) =>
              paint.foregroundPainter != null &&
              '${paint.foregroundPainter.runtimeType}'
                  .contains('StatusCardCorners'),
        )
        .toList();
    expect(cornerPainters, isEmpty);
  });
}
