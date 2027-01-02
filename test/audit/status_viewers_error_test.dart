// سبب الملف: عدّاد المشاهدين كان بيرجّع صفر لما قراءة الشبكة تفشل، فصاحب
// الحالة بيقرا «لا مشاهدات بعد» — وهو مش عارف أصلًا، مش إن محدش شاف.
// «صفر» و«مش قادر أجيب» حاجتين مختلفين ولازم يبانوا مختلفين.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import '../fake_status_repository.dart';

void main() {
  final DateTime now = DateTime(2026, 12, 22, 18);

  StatusItem mine() => fakeTextStatus(
        id: 's1',
        userId: 'me',
        text: 'حالتي',
        createdAt: now.subtract(const Duration(minutes: 5)),
      );

  Future<void> open(WidgetTester tester, FakeStatusRepository repo) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (BuildContext context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StatusViewerScreen(
                    groups: <StatusGroup>[
                      StatusGroup(
                        author: fakeAuthor('me', 'أنا'),
                        items: <StatusItem>[mine()],
                        seenIds: <String>{},
                      ),
                    ],
                    initialGroup: 0,
                    repository: repo,
                    meId: 'me',
                    now: () => now,
                    textDuration: const Duration(seconds: 5),
                    imageDuration: const Duration(seconds: 5),
                  ),
                ),
              ),
              child: const Text('افتح'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(StatusViewerScreen), findsOneWidget);
  }

  testWidgets('فشل قراءة المشاهدين بيقول «مش قادر»، مش «لا مشاهدات بعد»',
      (tester) async {
    final FakeStatusRepository repo = FakeStatusRepository();
    repo.viewersError = StateError('offline');
    await open(tester, repo);

    expect(find.text('لا مشاهدات بعد'), findsNothing,
        reason: 'الشبكة المقطوعة مش صفر مشاهدين');
    expect(find.text('مش قادر أجيب المشاهدين'), findsOneWidget,
        reason: 'الفشل لازم يبان كفشل');
  });

  testWidgets('صفر مشاهدين حقيقي لسه بيقول «لا مشاهدات بعد»', (tester) async {
    final FakeStatusRepository repo = FakeStatusRepository();
    await open(tester, repo);

    expect(find.text('لا مشاهدات بعد'), findsOneWidget,
        reason: 'العدّاد الحقيقي بصفر لازم يفضل زي ما هو');
  });
}
