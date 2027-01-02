@Tags(['golden'])
library;

// لقطات الحاجات اللي اتفكّت بعد باتشات الـSQL (131–138): مراجعة البلاغات،
// وشاشة الخصوصية بالصفوف اللي بقت ظاهرة (مين يقدر يضيفني للمجموعات +
// الرسائل المختفية الافتراضية).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/domain/models/app_user.dart';
import 'package:messenger/domain/models/content_report.dart';
import 'package:messenger/domain/models/privacy_settings.dart';
import 'package:messenger/features/admin/reports_repository.dart';
import 'package:messenger/features/admin/reports_review_screen.dart';
import 'package:messenger/features/settings/privacy_settings_screen.dart';
import 'package:messenger/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../fake_repository.dart';

class _FakeReports implements ReportsRepository {
  _FakeReports(this.items);
  final List<ContentReport> items;
  @override
  Future<bool> isReviewer() async => true;
  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async =>
      items;
  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {}
}

ContentReport _r(
  String id, {
  String kind = 'message',
  ReportStatus status = ReportStatus.pending,
  String preview = 'كلام وحش',
  String reason = 'إساءة أو كراهية',
  String reporter = 'سارة',
  String? target = 'u1',
}) =>
    ContentReport(
      id: id,
      targetKind: kind,
      reason: reason,
      createdAt: DateTime(2026, 12, 24, 4, 46),
      status: status,
      reporterName: reporter,
      targetUserId: target,
      targetPreview: preview,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('shot: مراجعة البلاغات 412 داكن', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ReportsReviewScreen(
        reports: _FakeReports(<ContentReport>[
          _r('r1', preview: 'إنت غبي ومش فاهم حاجة', reason: 'إساءة أو كراهية'),
          _r('r2',
              kind: 'user',
              preview: 'محمد',
              reason: 'احتيال أو نصب',
              reporter: 'علي'),
          _r('r3',
              kind: 'chat',
              preview: 'مجموعة العيلة',
              reason: 'محتوى مزعج أو سبام',
              status: ReportStatus.blocked,
              reporter: 'هدى'),
        ]),
        chat: FakeRepository(),
      ),
    ));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('sql_unlock_reports.png'),
    );
  });

  testWidgets('shot: الخصوصية 412 داكن — الصفوف الجديدة', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const AppUser me = AppUser(
      id: 'me',
      username: 'abdullah',
      displayName: 'عبدالله',
      onboarded: true,
    );
    final FakeRepository repo = FakeRepository(me: me);
    repo.privacy = const PrivacySettings(
      lastSeen: PrivacyScope.everyone,
      profilePhoto: PrivacyScope.everyone,
      about: PrivacyScope.everyone,
      status: PrivacyScope.everyone,
      readReceipts: true,
      mediaAutoDownload: <MediaNetwork>{MediaNetwork.wifi},
      // السيرفر بقى بيرجّع العمودين بعد patch_135 و patch_132.
      hasGroupsAdd: true,
      hasDefaultDisappearing: true,
      defaultDisappearingSeconds: 604800,
    );

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (BuildContext context, Widget? child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child ?? const SizedBox.shrink(),
      ),
      home: PrivacySettingsScreen(repository: repo),
    ));
    await tester.pumpAndSettle();

    // الصفوف الجديدة تحت، فبنمرّر لحد «مين يقدر يضيفني للمجموعات».
    await tester.scrollUntilVisible(find.text('مين يقدر يضيفني للمجموعات'), 160);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('sql_unlock_privacy.png'),
    );
  });
}
