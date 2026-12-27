// مراجعة البلاغات: القايمة والفلاتر، والحظر والتجاهل بيكتبوا الحالة
// على الصف فعلًا، والحظر بينادي حظر الحساب (`admin_set_user_state`).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/admin_reports_tile.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'support/recording_admin_repository.dart';

class _FakeReports implements ReportsRepository {
  _FakeReports(this.items);

  List<ContentReport> items;
  final List<String> calls = <String>[];
  bool fail = false;

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    calls.add('load:${kind ?? '-'}:${status?.wire ?? '-'}');
    if (fail) throw StateError('boom');
    return items.where((ContentReport r) {
      if (kind != null && r.targetKind != kind) return false;
      if (status != null && r.status != status) return false;
      return true;
    }).toList();
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    calls.add('setStatus:$reportId:${status.wire}');
    items = <ContentReport>[
      for (final r in items)
        if (r.id == reportId)
          ContentReport(
            id: r.id,
            targetKind: r.targetKind,
            reason: r.reason,
            createdAt: r.createdAt,
            status: status,
            reporterName: r.reporterName,
            targetUserId: r.targetUserId,
            targetPreview: r.targetPreview,
          )
        else
          r,
    ];
  }
}

ContentReport _report(
  String id, {
  String kind = 'message',
  ReportStatus status = ReportStatus.pending,
  String? targetUser = 'u1',
  String preview = 'كلام وحش',
  String reason = 'إساءة أو كراهية',
}) =>
    ContentReport(
      id: id,
      targetKind: kind,
      reason: reason,
      createdAt: DateTime(2026, 12, 24, 4, 46),
      status: status,
      reporterName: 'سارة',
      targetUserId: targetUser,
      targetPreview: preview,
    );

Future<({_FakeReports reports, FakeRepository chat, RecordingAdminRepository admin})>
    _pump(
  WidgetTester tester,
  List<ContentReport> items, {
  RecordingAdminRepository? admin,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final reports = _FakeReports(items);
  final chat = FakeRepository();
  final adminRepo = admin ?? RecordingAdminRepository();
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ReportsReviewScreen(reports: reports, chat: chat, admin: adminRepo),
  ));
  await tester.pumpAndSettle();
  return (reports: reports, chat: chat, admin: adminRepo);
}

Future<void> _pumpTile(
  WidgetTester tester, {
  required bool reviewer,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: ListView(
          children: <Widget>[
            AdminReportsTile(
              chat: FakeRepository(),
              reports: _FakeReports(<ContentReport>[_report('r1')]),
              checker: () async => reviewer,
            ),
          ],
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('B9 صف «البلاغات» مخفي لغير الأدمن', (WidgetTester tester) async {
    await _pumpTile(tester, reviewer: false);
    expect(find.text('البلاغات'), findsNothing);
  });

  testWidgets('B10 صف «البلاغات» ظاهر للأدمن وبيفتح الشاشة',
      (WidgetTester tester) async {
    await _pumpTile(tester, reviewer: true);
    expect(find.text('البلاغات'), findsOneWidget);
    await tester.tap(find.text('البلاغات'));
    await tester.pumpAndSettle();
    expect(find.byType(ReportsReviewScreen), findsOneWidget);
  });

  testWidgets('B1 القايمة بتعرض النوع والسبب والمُبلِّغ والمعاينة',
      (WidgetTester tester) async {
    await _pump(tester, <ContentReport>[_report('r1')]);
    expect(find.textContaining('رسالة'), findsWidgets);
    expect(find.textContaining('إساءة أو كراهية'), findsOneWidget);
    expect(find.textContaining('سارة'), findsOneWidget);
    expect(find.textContaining('كلام وحش'), findsOneWidget);
    // «جديد» موجودة مرتين: شريحة الفلتر وشارة الحالة.
    expect(find.text('جديد'), findsWidgets);
  });

  testWidgets('B2 فلتر النوع بيروح للسيرفر بالفلتر',
      (WidgetTester tester) async {
    final ctx = await _pump(tester, <ContentReport>[
      _report('r1'),
      _report('r2', kind: 'user', preview: 'خالد'),
    ]);
    await tester.tap(find.widgetWithText(ChoiceChip, 'أشخاص'));
    await tester.pumpAndSettle();
    expect(ctx.reports.calls, contains('load:user:-'));
    expect(find.textContaining('شخص'), findsWidgets);
  });

  testWidgets('B3 فلتر الحالة «اتجاهل»', (WidgetTester tester) async {
    final ctx = await _pump(tester, <ContentReport>[
      _report('r1'),
      _report('r2', status: ReportStatus.dismissed),
    ]);
    await tester.tap(find.widgetWithText(ChoiceChip, 'اتجاهل'));
    await tester.pumpAndSettle();
    expect(ctx.reports.calls, contains('load:-:dismissed'));
  });

  testWidgets('B4 الحظر بينادي حظر الحساب ويكتب الحالة',
      (WidgetTester tester) async {
    final ctx = await _pump(tester, <ContentReport>[_report('r1')]);
    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();
    expect(find.text('تحظر حساب صاحب المحتوى؟'), findsOneWidget);
    await tester.tap(find.text('احظر'));
    await tester.pumpAndSettle();
    expect(ctx.admin.calls,
        contains('setUserState:u1:banned:بلاغ محتوى مخالف'),
        reason: 'الحظر اتنفّذ على السيرفر كحظر حساب');
    expect(ctx.chat.calls.any((String c) => c.startsWith('blockUser')), isFalse,
        reason: 'الحظر الشخصي مش بديل لحظر الحساب');
    expect(ctx.reports.calls, contains('setStatus:r1:blocked'),
        reason: 'الحالة اتكتبت على صف البلاغ');
  });

  testWidgets('B5 التجاهل بيكتب الحالة بس ومابيحظرش',
      (WidgetTester tester) async {
    final ctx = await _pump(tester, <ContentReport>[_report('r1')]);
    await tester.tap(find.text('تجاهل'));
    await tester.pumpAndSettle();
    expect(ctx.reports.calls, contains('setStatus:r1:dismissed'));
    expect(ctx.chat.calls.any((String c) => c.startsWith('blockUser')), isFalse);
  });

  testWidgets('B6 بلاغ مش ليه صاحب محتوى مابيحظرش',
      (WidgetTester tester) async {
    final ctx = await _pump(
        tester, <ContentReport>[_report('r1', targetUser: null)]);
    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();
    expect(find.textContaining('مالهوش هدف'), findsOneWidget);
    expect(ctx.chat.calls.any((String c) => c.startsWith('blockUser')), isFalse);
  });

  testWidgets('B7 بلاغ مقفول مابيعرضش إجراءات تانية',
      (WidgetTester tester) async {
    await _pump(tester, <ContentReport>[
      _report('r1', status: ReportStatus.blocked),
    ]);
    final blockButton = tester.widget<TextButton>(
      find.ancestor(of: find.text('حظر'), matching: find.byType(TextButton)),
    );
    expect(blockButton.onPressed, isNull);
  });

  testWidgets('B8 فشل التحميل بيقول للمستخدم',
      (WidgetTester tester) async {
    final ctx = await _pump(tester, <ContentReport>[_report('r1')]);
    ctx.reports.fail = true;
    await tester.tap(find.byTooltip('تحديث'));
    await tester.pumpAndSettle();
    expect(find.text('مش قادر أجيب البلاغات'), findsOneWidget);
  });
}
