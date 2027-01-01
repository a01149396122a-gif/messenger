import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/design_tokens.dart';

import 'fake_status_repository.dart';

/// فراغ أعلى شريط التقدم في عارض الحالة.
///
/// الشريط في المرجع ملزوق في أول الشاشة: مفيش فراغ بين شريط الحالة
/// وبينه. الكود كان بيحط `StatusSceneTokens.progressTopGap` = ١٠dp،
/// فبيطلع فراغ باين فوق الشريط (٣٤dp مع شريط حالة ٢٤dp).
void main() {
  final now = DateTime(2026, 12, 24, 14);

  Future<void> pumpViewer(WidgetTester tester, double topInset) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding(top: topInset);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        builder: (BuildContext context, Widget? child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('b', 'باسم'),
              items: <StatusItem>[
                fakeTextStatus(
                  id: 'b1',
                  userId: 'b',
                  text: 'حالة',
                  createdAt: now.subtract(const Duration(hours: 1)),
                ),
              ],
              seenIds: <String>{},
            ),
          ],
          initialGroup: 0,
          repository: FakeStatusRepository(),
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
          imageDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  double barsTop(WidgetTester tester) => tester
      .getTopLeft(find
          .byWidgetPredicate(
            (Widget w) => w is SizedBox && w.height == Sizes.progressBarHeight,
          )
          .first)
      .dy;

  testWidgets('مفيش فراغ بين شريط الحالة وشريط التقدم', (tester) async {
    await pumpViewer(tester, 24);
    // قبل الإصلاح كان ٣٤ = ٢٤ (شريط الحالة) + ١٠ (فراغ).
    expect(barsTop(tester), 24);
  });

  testWidgets('من غير شريط حالة الشريط في أول الشاشة', (tester) async {
    await pumpViewer(tester, 0);
    // قبل الإصلاح كان ١٠.
    expect(barsTop(tester), 0);
  });

  testWidgets('الشريط مش بيركب على اسم صاحب الحالة', (tester) async {
    await pumpViewer(tester, 24);
    final double barsBottom = barsTop(tester) + Sizes.progressBarHeight;
    expect(tester.getTopLeft(find.text('باسم')).dy,
        greaterThan(barsBottom));
  });
}
