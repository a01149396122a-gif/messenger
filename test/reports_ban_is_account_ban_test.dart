// زرار الحظر في شاشة مراجعة البلاغات = حظر **حساب**، مش حظر شخصي.
//
// قبل الإصلاح كان بينادي `blockUser`، وده بيكتب في `blocked_users` بين
// المالك والمخالف: المخالف بيكمّل يبعت لكل الناس، والبلاغ بيتعلّم
// «اتحظر». التستات دي بتثبّت إن الزرار بينادي `admin_set_user_state`
// (اللي بينشر الحظر على أجهزة المخالف كمان) وإن `blockUser` مابيتنادىش.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_repository.dart';
import 'support/recording_admin_repository.dart';

class _Reports implements ReportsRepository {
  _Reports(this.items);

  List<ContentReport> items;
  final List<String> calls = <String>[];

  @override
  Future<bool> isReviewer() async => true;

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    calls.add('load:${kind ?? '-'}:${status?.wire ?? '-'}');
    return items.where((ContentReport r) {
      if (kind != null && r.targetKind != kind) return false;
      if (status != null && r.status != status) return false;
      return true;
    }).toList();
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    calls.add('setStatus:$reportId:${status.wire}');
  }
}

ContentReport _report(String id) => ContentReport(
      id: id,
      targetKind: 'message',
      reason: 'إساءة أو كراهية',
      createdAt: DateTime(2026, 12, 27, 9, 30),
      status: ReportStatus.pending,
      reporterName: 'سارة',
      targetUserId: 'u1',
      targetPreview: 'كلام وحش',
    );

Future<({_Reports reports, FakeRepository chat, RecordingAdminRepository admin})>
    _pump(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final reports = _Reports(<ContentReport>[_report('r1')]);
  final chat = FakeRepository();
  final admin = RecordingAdminRepository();

  await tester.pumpWidget(MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.dark(),
    builder: (BuildContext context, Widget? child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: ReportsReviewScreen(reports: reports, chat: chat, admin: admin),
  ));
  await tester.pumpAndSettle();

  return (reports: reports, chat: chat, admin: admin);
}

void main() {
  testWidgets('الحظر بينادي setUserState (حظر حساب) مش blockUser',
      (WidgetTester tester) async {
    final ctx = await _pump(tester);

    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();

    // الدايلوج بيقول إنه حظر حساب وأجهزة، مش منع مراسلة
    // نصين فيهما «حظر حساب»: العنوان «تحظر حساب صاحب المحتوى؟» والجسم
    // «ده حظر حساب: هيقفل حسابه…» — الاتنين مقصودين.
    expect(find.textContaining('حظر حساب'), findsNWidgets(2));
    expect(find.textContaining('الطرفين من المراسلة'), findsNothing);

    await tester.tap(find.text('احظر'));
    await tester.pumpAndSettle();

    expect(
      ctx.admin.calls,
      contains('setUserState:u1:banned:بلاغ محتوى مخالف'),
      reason: 'الحظر لازم يروح للسيرفر كحظر حساب',
    );
    expect(
      ctx.chat.calls.any((String c) => c.startsWith('blockUser')),
      isFalse,
      reason: 'الحظر الشخصي مش بديل لحظر الحساب',
    );
    expect(ctx.reports.calls, contains('setStatus:r1:blocked'));
  });

  testWidgets('لو حظر الحساب فشل، البلاغ مابيتعلّمش «اتحظر»',
      (WidgetTester tester) async {
    final ctx = await _pump(tester);
    ctx.admin.failBan = true;

    await tester.tap(find.text('حظر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('احظر'));
    await tester.pumpAndSettle();

    expect(
      ctx.reports.calls.any((String c) => c.endsWith(':blocked')),
      isFalse,
      reason: 'حالة البلاغ بتتكتب بعد نجاح الحظر بس',
    );
  });
}
