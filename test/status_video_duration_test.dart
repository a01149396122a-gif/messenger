import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:messenger/theme/status_tokens.dart';

import 'fake_status_repository.dart';

/// الفيديو في العارض لازم يمشي على مدته الحقيقية.
///
/// قبل كده `_itemDuration` كان بيرجّع مدة النص (٥ ثواني) لكل حاجة مش صورة،
/// ففيديو ١٢ ثانية كان بيتقفل بعد ٥ ثواني مهما كانت `duration_ms` في الصف.
void main() {
  final now = DateTime(2026, 12, 20, 18);

  List<StatusGroup> groupWith(StatusItem first) => <StatusGroup>[
        StatusGroup(
          author: fakeAuthor('b', 'باسم'),
          items: <StatusItem>[
            first,
            fakeTextStatus(
              id: 'b2',
              userId: 'b',
              text: 'التانية',
              createdAt: now.subtract(const Duration(minutes: 30)),
            ),
          ],
          seenIds: <String>{},
        ),
      ];

  Future<void> openViewer(
    WidgetTester tester,
    FakeStatusRepository repository,
    List<StatusGroup> groups,
  ) async {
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
                        groups: groups,
                        initialGroup: 0,
                        repository: repository,
                        meId: 'me',
                        now: () => now,
                        textDuration: const Duration(seconds: 5),
                        imageDuration: const Duration(seconds: 5),
                        // المشغل الحقيقي بيبلّغ إنه جاهز بعد ما يفتح، والعدّاد
                        // ما بيمشيش قبل كده. الاختبار بيمرّر بديل بينادي
                        // «جاهز» في أول فريم — نفس الإشارة اللي بتيجي من
                        // المشغل في الإنتاج، بدل ما يفترض إنه جاهز من الأول.
                        videoBuilder: (StatusItem item, VoidCallback onReady) =>
                            Builder(
                          builder: (BuildContext context) {
                            WidgetsBinding.instance
                                .addPostFrameCallback((_) => onReady());
                            return const SizedBox.expand();
                          },
                        ),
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('فيديو ١٢ ثانية بيفضل معروض بعد ٥ ثواني', (tester) async {
    final repository = FakeStatusRepository();
    final video = fakeVideoStatus(
      id: 'b1',
      userId: 'b',
      durationMs: 12000,
      createdAt: now.subtract(const Duration(minutes: 45)),
    );

    await openViewer(tester, repository, groupWith(video));

    // مدة النص ٥ ثواني — لو الفيديو بياخدها كان اتنقل للتانية هنا.
    await tester.pump(const Duration(milliseconds: 5500));
    expect(find.text('التانية'), findsNothing);

    // بعد ١٢ ثانية كاملة بينتقل للحالة اللي بعدها.
    await tester.pump(const Duration(milliseconds: 7000));
    expect(find.text('التانية'), findsOneWidget);
  });

  testWidgets('فيديو من غير duration_ms بياخد المدة الكاملة مش ٥ ثواني',
      (tester) async {
    final repository = FakeStatusRepository();
    final video = fakeVideoStatus(
      id: 'b1',
      userId: 'b',
      createdAt: now.subtract(const Duration(minutes: 45)),
    );

    await openViewer(tester, repository, groupWith(video));

    await tester.pump(const Duration(milliseconds: 5500));
    expect(find.text('التانية'), findsNothing);
  });

  // حد فيديو الحالة بقى ٩٠ ثانية (`statusVideoMaxMs = 90000` في
  // status_tokens.dart، والمنشئ بيرفض أي فيديو أطول)، فالتست القديم اللي
  // كان بيستنى القصّ عند ٦٠ بقى بيقيس رقم اتغيّر بقصد.
  testWidgets('فيديو أطول من ٩٠ ثانية بيتقفل عند الحد', (tester) async {
    final repository = FakeStatusRepository();
    // صف قديم/غريب بمدة أكبر من حد العميل: العارض بيقصّها على ٩٠ ثانية.
    final video = fakeVideoStatus(
      id: 'b1',
      userId: 'b',
      durationMs: 600000,
      createdAt: now.subtract(const Duration(minutes: 45)),
    );

    await openViewer(tester, repository, groupWith(video));

    await tester.pump(const Duration(milliseconds: 91000));
    expect(find.text('التانية'), findsOneWidget);
  });

  group('statusDurationLabel', () {
    // الأرقام عربية زي باقي التطبيق (`statusDurationLabel` بتمرّر على
    // `Ar.digits`)، فالتست القديم اللي كان بيستنى `1:00` لاتيني كان غلط.
    test('٦٠ ثانية تطلع دقيقة مش ٠:٦٠', () {
      expect(statusDurationLabel(60000), '١:٠٠');
      expect(statusDurationLabel(61000), '١:٠١');
      expect(statusDurationLabel(3000), '٠:٠٣');
      expect(statusDurationLabel(0), '٠:٠٠');
    });
  });

  group('statusPublishTimeoutFor', () {
    test('النص بياخد السقف الثابت', () {
      expect(statusPublishTimeoutFor(0), statusPublishTimeout);
    });

    test('الفيديو بياخد وقت أطول من ٤٥ ثانية على حسب حجمه', () {
      final small = statusPublishTimeoutFor(1 * 1024 * 1024);
      final big = statusPublishTimeoutFor(150 * 1024 * 1024);
      expect(small, greaterThan(statusPublishTimeout));
      expect(big, greaterThan(small));
      // السقف الأقصى ٣٠ دقيقة.
      expect(big, lessThanOrEqualTo(const Duration(minutes: 30)));
    });
  });
}
