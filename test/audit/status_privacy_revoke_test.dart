// سبب الملف: خصوصية الحالة بتتغيّر من عند صاحبها وهي مفتوحة عند المشاهد.
// المحتوى اللي اتقرا مرة كان بيفضل معروض من الذاكرة بعد ما الجمهور يتضيّق أو
// الحالة تتشال، لأن العارض مكانش بيعيد قراءة الفيد عند الرجوع للتطبيق.
// وشرط مقابل: فشل القراءة (شبكة) مش دليل على الإلغاء، فمينفعش يقفل الحالة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import '../fake_status_repository.dart';

class _RevokingRepo extends FakeStatusRepository {
  _RevokingRepo({super.feed});
  bool visible = true;
  int feeds = 0;

  @override
  Future<StatusFeed> loadFeed() async {
    feeds++;
    if (!visible) return const StatusFeed.empty();
    return super.loadFeed();
  }
}

void main() {
  final DateTime now = DateTime(2026, 12, 22, 18);

  Future<void> open(
    WidgetTester tester,
    StatusRepository repo,
    List<StatusGroup> groups,
  ) async {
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
                    groups: groups,
                    initialGroup: 0,
                    repository: repo,
                    meId: 'me',
                    now: () => now,
                    // ساعة، مش ٥ ثواني: العارض بيقفل لوحده لما عدّاد الحالة
                    // يخلص، وده كان بيلخبط التست — إحنا بنقيس سبب القفل،
                    // مش العدّاد.
                    textDuration: const Duration(hours: 1),
                    imageDuration: const Duration(hours: 1),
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

  Future<void> backgroundAndReturn(WidgetTester tester) async {
    // الدورة الكاملة إلزامية: Flutter بيرمي «Invalid state transition» لو
    // قفزت. الترتيب المسموح: resumed → inactive → hidden → paused، والرجوع
    // بالعكس. أي اختصار (paused → resumed أو paused → inactive) بيفشل.
    for (final AppLifecycleState step in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(step);
      await tester.pump();
    }
    // **مش pumpAndSettle — السطر اللي كان هنا هو نفسه اللي بيفشل:**
    // العارض شغّال بـTicker بيرسم كل فريم، فـpumpAndSettle ما بيوصلش لحالة
    // ساكنة أبدًا طول ما العارض مفتوح (timeout).
    //
    // و**مش عدد ثابت من الـpumps**: قفلة الـroute نفسها حركة (~٣٠٠ms)، فلو
    // وقفنا قبلها الـ`findsNothing` بيفشل والعارض كان بيتقفل عادي. بنقدّم
    // وقت لحد ما العارض يختفي، بسقف ٣ ثواني — ومهلة عرض الحالة ٥ دقايق
    // (`status_viewer_screen.dart:562`)، ف٣ ثواني عمرها ما تقفلها لوحدها:
    // أي قفلة في التست ده بتبقى من التحقق، مش من العدّاد.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    for (int i = 0; i < 60; i++) {
      if (find.byType(StatusViewerScreen).evaluate().isEmpty) break;
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  List<StatusGroup> groupsOf(StatusItem item) => <StatusGroup>[
        StatusGroup(
          author: fakeAuthor('a', 'أحمد'),
          items: <StatusItem>[item],
          seenIds: <String>{},
        ),
      ];

  testWidgets('الحالة اللي اتشالت أو الجمهور اتضيّق بتقفل عند الرجوع',
      (tester) async {
    final StatusItem item = fakeTextStatus(
      id: 's1',
      userId: 'a',
      text: 'سري',
      createdAt: now.subtract(const Duration(minutes: 5)),
    );
    final _RevokingRepo repo = _RevokingRepo();
    await open(tester, repo, groupsOf(item));

    repo.visible = false;
    await backgroundAndReturn(tester);

    expect(repo.feeds, greaterThan(0),
        reason: 'الرجوع لازم يعيد قراءة الفيد');
    expect(find.byType(StatusViewerScreen), findsNothing,
        reason: 'حالة مش مسموح أشوفها مينفعش تفضل معروضة');
  });

  testWidgets('فشل القراءة مش سبب لقفل الحالة', (tester) async {
    final StatusItem item = fakeTextStatus(
      id: 's1',
      userId: 'a',
      text: 'سري',
      createdAt: now.subtract(const Duration(minutes: 5)),
    );
    final _RevokingRepo repo = _RevokingRepo();
    await open(tester, repo, groupsOf(item));

    repo.loadError = StateError('offline');
    await backgroundAndReturn(tester);

    expect(find.byType(StatusViewerScreen), findsOneWidget,
        reason: 'الشبكة المقطوعة مش دليل إن الحالة اتشالت');
  });
}
