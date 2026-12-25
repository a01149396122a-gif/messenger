import '../../domain/models/content_report.dart';

/// تجميع بلاغات نفس المستخدم — من غير أي نداء سيرفر إضافي.
///
/// `admin_reports_feed` بيرجّع كل بلاغ لوحده؛ الشاشة كانت بتخلي المالك
/// يفتحهم واحد واحد. التجميع هنا بيخلّي «٦ بلاغات على نفس الشخص» تبان
/// كحالة واحدة: عدد، حالات، وقرار واحد.
class ReportedUser {
  const ReportedUser({
    required this.userId,
    required this.name,
    required this.reports,
  });

  /// حساب صاحب المحتوى المبلَّغ عنه (فاضي لو البلاغ مش مربوط بحساب).
  final String userId;
  final String name;
  final List<ContentReport> reports;

  int get total => reports.length;

  int get pending =>
      reports.where((ContentReport r) => r.status == ReportStatus.pending).length;

  int get blocked =>
      reports.where((ContentReport r) => r.status == ReportStatus.blocked).length;

  int get dismissed =>
      reports.where((ContentReport r) => r.status == ReportStatus.dismissed).length;

  /// أعلى حالة بين البلاغات — بتحكم شكل الشارة.
  ReportStatus get worst => pending > 0
      ? ReportStatus.pending
      : blocked > 0
          ? ReportStatus.blocked
          : ReportStatus.dismissed;
}

/// بلاغات نفس المستخدم لبلاغ واحد — الأحدث الأول.
List<ContentReport> reportsForSameUser(
  List<ContentReport> all,
  ContentReport report,
) {
  final String? id = report.targetUserId;
  if (id == null || id.isEmpty) return <ContentReport>[report];
  final List<ContentReport> same =
      all.where((ContentReport r) => r.targetUserId == id).toList()
        ..sort((ContentReport a, ContentReport b) =>
            b.createdAt.compareTo(a.createdAt));
  return same;
}

/// تجميع القايمة كلها بالمستخدم، الأكتر بلاغات الأول.
///
/// البلاغات اللي مالهاش صاحب حساب (مش user id) بتتجمع تحت مفتاح واحد
/// باسم «مستخدم مش معروف» — عشان ما تختفيش من القايمة.
List<ReportedUser> groupReportsByUser(List<ContentReport> all) {
  final Map<String, List<ContentReport>> byUser = <String, List<ContentReport>>{};
  for (final ContentReport report in all) {
    final String key = (report.targetUserId ?? '').isEmpty
        ? '__unknown__'
        : report.targetUserId!;
    byUser.putIfAbsent(key, () => <ContentReport>[]).add(report);
  }

  final List<ReportedUser> users = <ReportedUser>[
    for (final MapEntry<String, List<ContentReport>> entry in byUser.entries)
      ReportedUser(
        userId: entry.key == '__unknown__' ? '' : entry.key,
        name: _nameOf(entry.value),
        reports: entry.value
          ..sort((ContentReport a, ContentReport b) =>
              b.createdAt.compareTo(a.createdAt)),
      ),
  ];

  users.sort((ReportedUser a, ReportedUser b) {
    // الأكتر بلاغات مفتوحة الأول، وبعدين الأكتر إجمالًا، وبعدين الأحدث.
    final int byPending = b.pending.compareTo(a.pending);
    if (byPending != 0) return byPending;
    final int byTotal = b.total.compareTo(a.total);
    if (byTotal != 0) return byTotal;
    return b.reports.first.createdAt.compareTo(a.reports.first.createdAt);
  });
  return users;
}

String _nameOf(List<ContentReport> reports) {
  for (final ContentReport report in reports) {
    final String name = report.displayName.trim();
    if (name.isNotEmpty && name != 'مستخدم') return name;
  }
  return 'مستخدم مش معروف';
}
