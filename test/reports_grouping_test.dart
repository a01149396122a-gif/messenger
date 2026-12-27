// تجميع بلاغات نفس المستخدم: العدد الصح، الحظر الجماعي نداء واحد لكل
// بلاغ، ومفيش إجراء من غير تأكيد.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/admin_models.dart';
import 'package:messenger/features/admin/admin_repository.dart';
import 'package:messenger/features/admin/reported_users.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';

/// إدارة وهمية: الشاشة بتحظر عن طريق `AdminRepository.setUserState`، ولو
/// الريبو ده مش محقون الشاشة بتحاول تبني واحد على Supabase (مش مهيّأ في
/// التست) فالنداء بيفشل والحظر مابيتمش — وده اللي كان بيخلّي التست يفشل
/// من غير ما يكون فيه عيب في الشاشة.
class _FakeAdmin implements AdminRepository {
  final List<String> banned = <String>[];

  @override
  Future<void> setUserState(
    String userId,
    AdminUserState state, {
    String? reason,
  }) async {
    banned.add('$userId:${state.name}');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

ContentReport _report({
  required String id,
  String? userId = 'u2',
  String name = 'منى سليم',
  ReportStatus status = ReportStatus.pending,
  int minutesAgo = 0,
}) =>
    ContentReport(
      id: id,
      targetKind: 'message',
      reason: 'محتوى مخالف',
      createdAt: DateTime(2026, 12, 24, 10).subtract(Duration(minutes: minutesAgo)),
      status: status,
      reporterName: 'مبلّغ',
      targetUserId: userId,
      targetName: name,
      targetPreview: 'نص',
    );

class _FakeReports implements ReportsRepository {
  _FakeReports(this.items);

  List<ContentReport> items;
  final List<String> calls = <String>[];

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    calls.add('load');
    return items;
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    calls.add('status:$reportId:${status.wire}');
    items = <ContentReport>[
      for (final ContentReport r in items)
        if (r.id == reportId)
          ContentReport(
            id: r.id,
            targetKind: r.targetKind,
            reason: r.reason,
            createdAt: r.createdAt,
            status: status,
            reporterName: r.reporterName,
            targetUserId: r.targetUserId,
            targetName: r.targetName,
            targetPreview: r.targetPreview,
          )
        else
          r,
    ];
  }
}

Future<void> _pump(WidgetTester tester, Widget home) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: home,
    ),
  );
  await tester.pump();
  await tester.pump();
}

void main() {
  group('التجميع', () {
    test('بيعدّ البلاغات لكل مستخدم ويفصل الحالات', () {
      final List<ReportedUser> users = groupReportsByUser(<ContentReport>[
        _report(id: 'r1', userId: 'u2'),
        _report(id: 'r2', userId: 'u2', status: ReportStatus.blocked),
        _report(id: 'r3', userId: 'u2'),
        _report(id: 'r4', userId: 'u3', name: 'كريم'),
      ]);
      final ReportedUser mona = users.firstWhere((ReportedUser u) => u.userId == 'u2');
      expect(mona.total, 3);
      expect(mona.pending, 2);
      expect(mona.blocked, 1);
      expect(users.first.userId, 'u2', reason: 'الأكتر بلاغات الأول');
    });

    test('بلاغات من غير صاحب حساب بتتجمع مع بعض', () {
      final List<ReportedUser> users = groupReportsByUser(<ContentReport>[
        _report(id: 'r1', userId: null),
        _report(id: 'r2', userId: null),
      ]);
      expect(users.length, 1);
      expect(users.first.total, 2);
      expect(users.first.userId, '');
    });
  });

  group('شاشة المراجعة', () {
    testWidgets('سطر «على نفس المستخدم» بيعرض العدد الصح',
        (WidgetTester tester) async {
      final _FakeReports repo = _FakeReports(<ContentReport>[
        _report(id: 'r1'),
        _report(id: 'r2', minutesAgo: 5),
        _report(id: 'r3', minutesAgo: 9),
      ]);
      await _pump(
        tester,
        ReportsReviewScreen(reports: repo, chat: FakeRepository()),
      );
      expect(
        find.text('على نفس المستخدم: ٢ بلاغات تانية'),
        findsNWidgets(3),
      );
    });

    testWidgets('الحظر الجماعي: تأكيد واضح + نداء لكل بلاغ',
        (WidgetTester tester) async {
      final _FakeReports repo = _FakeReports(<ContentReport>[
        _report(id: 'r1'),
        _report(id: 'r2', minutesAgo: 5),
        _report(id: 'r3', minutesAgo: 9, status: ReportStatus.dismissed),
      ]);
      final _FakeAdmin admin = _FakeAdmin();
      await _pump(
        tester,
        ReportsReviewScreen(
          reports: repo,
          chat: FakeRepository(),
          admin: admin,
        ),
      );
      await tester.tap(find.text('على نفس المستخدم: ٢ بلاغات تانية').first);
      await tester.pumpAndSettle();
      expect(find.text('بلاغات على منى سليم'), findsOneWidget);
      await tester.tap(find.text('احظر واقفل ٢ بلاغ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('هتقفل ٢ بلاغ مفتوح'), findsOneWidget);
      await tester.tap(find.text('احظر واقفل'));
      await tester.pumpAndSettle();

      // بلاغين مفتوحين بس — الملغى مايتلمسش.
      expect(repo.calls.where((String c) => c.startsWith('status:')).toList(),
          <String>['status:r1:blocked', 'status:r2:blocked']);
    });

    testWidgets('إلغاء التأكيد مابيبعتش أي نداء',
        (WidgetTester tester) async {
      final _FakeReports repo = _FakeReports(<ContentReport>[
        _report(id: 'r1'),
        _report(id: 'r2', minutesAgo: 5),
      ]);
      await _pump(
        tester,
        ReportsReviewScreen(reports: repo, chat: FakeRepository()),
      );
      await tester.tap(find.text('على نفس المستخدم: ١ بلاغات تانية').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('احظر واقفل ٢ بلاغ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('إلغاء'));
      await tester.pumpAndSettle();
      expect(repo.calls.where((String c) => c.startsWith('status:')), isEmpty);
    });
  });
}
