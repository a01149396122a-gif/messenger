import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/status.dart';
import 'package:messenger/data/status_repository.dart';
import 'package:messenger/features/status/status_viewer_screen.dart';
import 'package:messenger/theme/app_theme.dart';

import 'fake_status_repository.dart';

/// ريبو بيسجّل أي حالة اتقرا تفاعلها أو عدد مشاهداتها، وبيفشل التسجيل
/// أول مرة لو الطلب ده.
class RecordingStatusRepository extends FakeStatusRepository {
  RecordingStatusRepository({super.feed});

  final List<String> countedStatuses = <String>[];
  final List<String> reactionLoads = <String>[];
  final List<String> watched = <String>[];

  /// أكشنات المشاهدة اللي تفشل أول مرة: status id → كام مرة تفشل.
  final Map<String, int> failViews = <String, int>{};

  @override
  Future<void> markViewed(String statusId) async {
    final remaining = failViews[statusId] ?? 0;
    if (remaining > 0) {
      failViews[statusId] = remaining - 1;
      throw StateError('offline');
    }
    await super.markViewed(statusId);
  }

  @override
  Future<int> viewerCount(String statusId) async {
    countedStatuses.add(statusId);
    return super.viewerCount(statusId);
  }

  @override
  Future<StatusReactions> reactions(String statusId) async {
    reactionLoads.add(statusId);
    return super.reactions(statusId);
  }

  @override
  Stream<String> watchReactionChanges(String statusId) {
    watched.add(statusId);
    return const Stream<String>.empty();
  }
}

void main() {
  final now = DateTime(2026, 12, 22, 18);

  StatusItem live(String id, String userId, {required int hoursAgo}) =>
      fakeTextStatus(
        id: id,
        userId: userId,
        text: id,
        createdAt: now.subtract(Duration(hours: hoursAgo)),
      );

  StatusItem expired(String id, String userId) => fakeTextStatus(
        id: id,
        userId: userId,
        text: id,
        createdAt: now.subtract(const Duration(hours: 30)),
      );

  Future<void> openViewer(
    WidgetTester tester,
    StatusRepository repository,
    List<StatusGroup> groups, {
    String meId = 'me',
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
                        groups: groups,
                        initialGroup: initialGroup,
                        repository: repository,
                        meId: meId,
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('الرجوع مش بيرجّع حالة منتهية للشاشة', (tester) async {
    final repository = RecordingStatusRepository();
    await openViewer(tester, repository, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[
          expired('e1', 'a'),
          live('l1', 'a', hoursAgo: 2),
          live('l2', 'a', hoursAgo: 1),
        ],
        seenIds: <String>{},
      ),
    ], meId: 'me');

    // فتحنا على l1 (المنتهية اتخطت)، وبعدها بنروح لـ l2 عن طريق الانتقال.
    expect(find.text('l1'), findsOneWidget);
    final size = tester.getSize(find.byType(StatusViewerScreen));
    await tester.tapAt(Offset(size.width * 0.15, size.height * 0.6));
    await tester.pump();
    expect(find.text('l2'), findsOneWidget);

    // الرجوع (يمين الشاشة) لازم ينزل على l1 مش على المنتهية e1.
    await tester.tapAt(Offset(size.width * 0.85, size.height * 0.6));
    await tester.pump();
    expect(find.text('l1'), findsOneWidget);
    expect(find.text('e1'), findsNothing);

    // والرجوع تاني من أول حالة شغالة بيفضل مكانه، مش بيعرض e1.
    await tester.tapAt(Offset(size.width * 0.85, size.height * 0.6));
    await tester.pump();
    expect(find.text('e1'), findsNothing);
    expect(find.text('l1'), findsOneWidget);
  });

  testWidgets('الانتقال لشخص حالاته كلها منتهية بيتخطاه', (tester) async {
    final repository = RecordingStatusRepository();
    await openViewer(tester, repository, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('a', 'أحمد'),
        items: <StatusItem>[live('a1', 'a', hoursAgo: 1)],
        seenIds: <String>{},
      ),
      StatusGroup(
        author: fakeAuthor('b', 'باسم'),
        items: <StatusItem>[expired('b1', 'b')],
        seenIds: <String>{},
      ),
      StatusGroup(
        author: fakeAuthor('c', 'كريم'),
        items: <StatusItem>[live('c1', 'c', hoursAgo: 1)],
        seenIds: <String>{},
      ),
    ], meId: 'me');

    expect(find.text('a1'), findsOneWidget);

    // سحب لليسار = الشخص اللي بعده. باسم حالاته كلها منتهية، فالمفروض
    // ننزل على كريم.
    await tester.fling(
      find.byType(StatusViewerScreen),
      const Offset(-300, 0),
      1000,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('b1'), findsNothing);
    expect(find.text('c1'), findsOneWidget);
  });

  testWidgets('عدّاد المشاهدات بيتحدّث لما ننتقل لحالة تانية', (tester) async {
    final repository = RecordingStatusRepository();
    repository.viewersByStatus = <String, List<StatusViewer>>{
      'm1': <StatusViewer>[
        StatusViewer(userId: 'u1', displayName: 'أ', viewedAt: now),
        StatusViewer(userId: 'u2', displayName: 'ب', viewedAt: now),
        StatusViewer(userId: 'u3', displayName: 'ج', viewedAt: now),
      ],
      'm2': <StatusViewer>[
        StatusViewer(userId: 'u1', displayName: 'أ', viewedAt: now),
      ],
    };

    await openViewer(tester, repository, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('me', 'أنا'),
        items: <StatusItem>[
          live('m1', 'me', hoursAgo: 2),
          live('m2', 'me', hoursAgo: 1),
        ],
        seenIds: <String>{},
      ),
    ]);

    await tester.pump();
    expect(find.text('٣ مشاهدين'), findsOneWidget);

    final size = tester.getSize(find.byType(StatusViewerScreen));
    await tester.tapAt(Offset(size.width * 0.15, size.height * 0.6));
    await tester.pump();
    await tester.pump();

    expect(repository.countedStatuses, contains('m2'));
    expect(find.text('مشاهدة واحدة'), findsOneWidget);
    expect(find.text('٣ مشاهدين'), findsNothing);
  });

  testWidgets('شريط التفاعل بيتحدّث لما ننتقل لحالة تانية', (tester) async {
    final repository = RecordingStatusRepository();
    repository.reactionsByStatus['b1'] = <String, List<String>>{
      '❤️': <String>['me'],
    };

    await openViewer(tester, repository, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('b', 'باسم'),
        items: <StatusItem>[
          live('b1', 'b', hoursAgo: 2),
          live('b2', 'b', hoursAgo: 1),
        ],
        seenIds: <String>{},
      ),
    ], meId: 'me');

    await tester.pump();
    expect(repository.reactionLoads, contains('b1'));

    final size = tester.getSize(find.byType(StatusViewerScreen));
    await tester.tapAt(Offset(size.width * 0.15, size.height * 0.6));
    await tester.pump();
    await tester.pump();

    // الحالة التانية بتقرا تفاعلاتها هي، والاشتراك الحى بيتنقل عليها.
    expect(repository.reactionLoads, contains('b2'));
    expect(repository.watched, contains('b2'));
  });

  testWidgets('مشاهدة فشلت بتتسجل تاني لما نرجع للحالة', (tester) async {
    final repository = RecordingStatusRepository();
    repository.failViews['b1'] = 1;

    await openViewer(tester, repository, <StatusGroup>[
      StatusGroup(
        author: fakeAuthor('b', 'باسم'),
        items: <StatusItem>[
          live('b1', 'b', hoursAgo: 2),
          live('b2', 'b', hoursAgo: 1),
        ],
        seenIds: <String>{},
      ),
    ], meId: 'me');

    await tester.pump();
    // أول محاولة فشلت: مفيش مشاهدة اتسجلت.
    expect(repository.viewed, isEmpty);

    final size = tester.getSize(find.byType(StatusViewerScreen));
    await tester.tapAt(Offset(size.width * 0.15, size.height * 0.6));
    await tester.pump();
    await tester.tapAt(Offset(size.width * 0.85, size.height * 0.6));
    await tester.pump();
    await tester.pump();

    // الرجوع للحالة بيعيد المحاولة، والمشاهدة اتسجلت.
    expect(repository.viewed, <String>['b2', 'b1']);
  });
}
