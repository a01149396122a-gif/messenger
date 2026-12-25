import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

void main() {
  final now = DateTime(2026, 12, 20, 18);

  List<StatusGroup> groups() => <StatusGroup>[
        StatusGroup(
          author: fakeAuthor('b', 'باسم'),
          items: <StatusItem>[
            fakeTextStatus(id: 'b1', userId: 'b', text: 'الأولى', createdAt: now.subtract(const Duration(hours: 2))),
            fakeTextStatus(id: 'b2', userId: 'b', text: 'التانية', createdAt: now.subtract(const Duration(hours: 1))),
          ],
          seenIds: <String>{},
        ),
        StatusGroup(
          author: fakeAuthor('c', 'كريم'),
          items: <StatusItem>[
            fakeTextStatus(id: 'c1', userId: 'c', text: 'حالة كريم', createdAt: now),
          ],
          seenIds: <String>{},
        ),
      ];

  Future<void> openViewer(
    WidgetTester tester,
    FakeStatusRepository repository, {
    int initialGroup = 0,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => StatusViewerScreen(
                        groups: groups(),
                        initialGroup: initialGroup,
                        repository: repository,
                        meId: 'me',
                        now: () => now,
                        textDuration: const Duration(seconds: 5),
                        imageDuration: const Duration(seconds: 5),
                      ),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    // ننتظر انتقال الصفحة يخلص قبل أي لمس جوه العارض.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('بيعرض الحالة ويسجّل المشاهدة مرة واحدة', (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);

    expect(find.text('الأولى'), findsOneWidget);
    expect(find.text('باسم'), findsOneWidget);
    expect(repository.viewed, <String>['b1']);

    // نفس الحالة تفضل معروضة فترة: مفيش تسجيل تاني.
    await tester.pump(const Duration(milliseconds: 100));
    expect(repository.viewed, <String>['b1']);
  });

  testWidgets('الانتقال التلقائي بيعدّي للحالة اللي بعدها وبعدها للي بعدها',
      (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('التانية'), findsOneWidget);
    expect(repository.viewed, <String>['b1', 'b2']);

    // آخر حالة عند باسم → أول حالة عند كريم
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('حالة كريم'), findsOneWidget);
    expect(find.text('كريم'), findsOneWidget);
    expect(repository.viewed, <String>['b1', 'b2', 'c1']);
  });

  testWidgets('الضغط على الشمال يودّي للتالية، وعلى اليمين يرجع', (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);

    final size = tester.view.physicalSize / tester.view.devicePixelRatio;
    // RTL: الشمال = التالي
    await tester.tapAt(Offset(size.width * 0.15, size.height * 0.6));
    await tester.pump();
    expect(find.text('التانية'), findsOneWidget);

    // اليمين = السابقة
    await tester.tapAt(Offset(size.width * 0.85, size.height * 0.6));
    await tester.pump();
    expect(find.text('الأولى'), findsOneWidget);
  });

  testWidgets('السحب لتحت بيقفل العارض', (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);

    await tester.drag(find.byType(StatusViewerScreen), const Offset(0, 300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(StatusViewerScreen), findsNothing);
    expect(find.text('افتح'), findsOneWidget);
  });

  testWidgets('حقل الرد بيتفضّى بعد الإرسال ومابيسيبش نص قديم', (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);

    final field = find.byType(TextField);
    await tester.enterText(field.first, 'رد أول');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.replies, contains('رد أول'));

    // الفتح التاني بيكتب رد جديد: لازم يكون لوحده مش ملزوق على القديم.
    await tester.enterText(field.first, 'رد تاني');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(repository.replies, <String>['رد أول', 'رد تاني']);
    expect(
      repository.replies.any((r) => r.contains('رد أول') && r.contains('رد تاني')),
      isFalse,
    );
  });

  testWidgets('نص الحالة الطويل بيلف على عرض الشاشة ومابيوسّعش الصفحة', (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final long = 'حالة طويلة جدًا ' * 120;
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('b', 'باسم'),
              items: <StatusItem>[
                fakeTextStatus(id: 'b1', userId: 'b', text: long, createdAt: now),
              ],
              seenIds: <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    final textFinder = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('حالة طويلة'),
    );
    expect(textFinder, findsOneWidget);
    final size = tester.getSize(textFinder);
    expect(size.width, lessThanOrEqualTo(1600.0));
    expect(tester.getSize(find.byType(StatusViewerScreen)).width, 1600.0);
  });

  testWidgets('زر الإرسال في شريط الرد مسمّى في شجرة الوصول', (tester) async {
    final handle = tester.ensureSemantics();
    final repository = FakeStatusRepository();
    await openViewer(tester, repository);
    expect(find.bySemanticsLabel('إرسال'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('زر الإغلاق بيقفل العارض فعلًا', (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => StatusViewerScreen(
                      groups: groups(),
                      initialGroup: 0,
                      repository: repository,
                      meId: 'me',
                      now: () => now,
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
    expect(find.byType(StatusViewerScreen), findsOneWidget);

    await tester.tap(find.byTooltip('إغلاق'));
    // انتقال الخروج بياخد ~700ms؛ لازم نعدّيه كله قبل ما نتأكد.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }

    expect(find.byType(StatusViewerScreen), findsNothing);
    expect(find.text('افتح'), findsOneWidget);
  });

  testWidgets('زرار المشاهدين لصاحب الحالة بس', (tester) async {
    final repository = FakeStatusRepository();

    await openViewer(tester, repository);
    // حالة باسم (مش حالتي): مفيش زرار مشاهدين ولا حذف.
    expect(find.byTooltip('المشاهدون'), findsNothing);
    expect(find.byTooltip('حذف الحالة'), findsNothing);
  });

  testWidgets('خلاص آخر حالة في آخر مجموعة بيقفل العارض', (tester) async {
    final repository = FakeStatusRepository();
    await openViewer(tester, repository, initialGroup: 1);

    expect(find.text('حالة كريم'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump(const Duration(milliseconds: 350));

    expect(find.byType(StatusViewerScreen), findsNothing);
  });

  testWidgets('حالتي: زرار المشاهدين والحذف ظاهرين', (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('me', 'أنا'),
              items: <StatusItem>[
                fakeTextStatus(
                  id: 'm1',
                  userId: 'me',
                  text: 'حالتي أنا',
                  createdAt: now,
                ),
              ],
              seenIds: const <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();

    // زرار المشاهدين بقى كبسولة تحت (مش أيقونة في الهيدر).
    expect(find.byTooltip('حذف الحالة'), findsOneWidget);
    expect(find.textContaining('مشاهد'), findsWidgets);
    // حالتي مش بتتسجل مشاهدة.
    expect(repository.viewed, isEmpty);
  });

  testWidgets('فشل الحذف بيظهر رسالة ومش بينتقل لحالة تانية', (tester) async {
    final repository = FakeStatusRepository()..deleteError = StateError('boom');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('me', 'أنا'),
              items: <StatusItem>[
                fakeTextStatus(id: 'm1', userId: 'me', text: 'حالتي أنا', createdAt: now),
                fakeTextStatus(id: 'm2', userId: 'me', text: 'التانية', createdAt: now),
              ],
              seenIds: const <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('حذف الحالة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('حذف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('مش قادر أحذف الحالة، جرّب تاني'), findsOneWidget);
    // لسه على نفس الحالة
    expect(find.text('حالتي أنا'), findsOneWidget);
    expect(repository.deleted, isEmpty);
  });

  testWidgets('بعد الحذف الحالة الممسوحة مابترجعش لما المستخدم يرجع لورا',
      (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('me', 'أنا'),
              items: <StatusItem>[
                fakeTextStatus(id: 'm1', userId: 'me', text: 'الأولى', createdAt: now),
                fakeTextStatus(id: 'm2', userId: 'me', text: 'التانية', createdAt: now),
              ],
              seenIds: const <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('حذف الحالة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('حذف'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(repository.deleted, <String>['m1']);
    // العارض بينتقل للتانية.
    expect(find.text('التانية'), findsOneWidget);

    // الرجوع لورا (يمين الشاشة) مايفتحش الحالة الممسوحة تاني.
    final size = tester.getSize(find.byType(StatusViewerScreen));
    await tester.tapAt(Offset(size.width * 0.85, size.height * 0.55));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('الأولى'), findsNothing);
    expect(find.text('التانية'), findsOneWidget);
  });

  testWidgets('الهيدر بيوري عمر الحالة والمتبقي مش الساعة بس', (tester) async {
    final repository = FakeStatusRepository();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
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
                  createdAt: now.subtract(const Duration(hours: 3)),
                ),
              ],
              seenIds: const <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('قبل ٣ س'), findsOneWidget);
    expect(find.textContaining('متبقي ٢١ س'), findsOneWidget);
  });

  testWidgets('الحفظ بيقول «بيتم الحفظ…» فورًا وبعدها النتيجة', (tester) async {
    final repository = FakeStatusRepository();
    repository.saveGate = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: StatusViewerScreen(
          groups: <StatusGroup>[
            StatusGroup(
              author: fakeAuthor('me', 'أنا'),
              items: <StatusItem>[
                fakeTextStatus(id: 'm1', userId: 'me', text: 'حالتي', createdAt: now),
              ],
              seenIds: const <String>{},
            ),
          ],
          initialGroup: 0,
          repository: repository,
          meId: 'me',
          now: () => now,
          textDuration: const Duration(seconds: 5),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byTooltip('المزيد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('حفظ على الجهاز'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // التنزيل لسه شغال: المستخدم لازم يشوف إن الحفظ بدأ ونسبة التقدّم.
    expect(find.textContaining('بيتم الحفظ'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    repository.saveGate!.complete();
    await tester.pump();
    // إخفاء «بيتم الحفظ…» بياخد أنيميشن قبل ما نتيجة الحفظ تظهر.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.text('تم الحفظ في /tmp/status'), findsOneWidget);
  });
}
