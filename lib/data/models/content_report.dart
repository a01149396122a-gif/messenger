/// بلاغ محتوى من `content_reports` مع معاينة المحتوى المبلَّغ عنه.
///
/// الصف جاي من `admin_reports_feed()` (patch_136): السيرفر بيجيب اسم
/// المُبلِّغ ومعاينة المحتوى وصاحب المحتوى، فالتطبيق مش بيقرا جداول
/// مش بتاعته.
class ContentReport {
  const ContentReport({
    required this.id,
    required this.targetKind,
    required this.reason,
    required this.createdAt,
    this.status = ReportStatus.pending,
    this.reviewedAt,
    this.reporterName = '',
    this.targetUserId,
    this.targetPreview = '',
  });

  final String id;

  /// `message` / `user` / `chat` — نفس قيد الجدول.
  final String targetKind;

  final String reason;
  final DateTime createdAt;
  final ReportStatus status;
  final DateTime? reviewedAt;
  final String reporterName;

  /// صاحب المحتوى المبلَّغ عنه — ده اللي بيتحظر.
  final String? targetUserId;

  /// نص الرسالة أو اسم الشخص/المجموعة.
  final String targetPreview;

  /// الاسم العربي لنوع الهدف.
  String get kindLabel => switch (targetKind) {
        'message' => 'رسالة',
        'user' => 'شخص',
        'chat' => 'مجموعة',
        _ => 'بلاغ',
      };

  static ContentReport? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['id'];
    if (id is! String || id.isEmpty) return null;
    return ContentReport(
      id: id,
      targetKind: raw['target_kind'] is String ? raw['target_kind'] as String : '',
      reason: raw['reason'] is String ? raw['reason'] as String : '',
      createdAt: _parse(raw['created_at']) ?? DateTime.now(),
      status: ReportStatus.fromWire(raw['status']),
      reviewedAt: _parse(raw['reviewed_at']),
      reporterName:
          raw['reporter_name'] is String ? raw['reporter_name'] as String : '',
      targetUserId:
          raw['target_user_id'] is String ? raw['target_user_id'] as String : null,
      targetPreview:
          raw['target_preview'] is String ? raw['target_preview'] as String : '',
    );
  }

  static DateTime? _parse(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;
}

/// حالة البلاغ: جديد / اتحظر صاحبه / اتجاهل.
enum ReportStatus {
  pending('new', 'جديد'),
  blocked('blocked', 'اتحظر'),
  dismissed('dismissed', 'اتجاهل');

  const ReportStatus(this.wire, this.label);

  /// القيمة اللي في العمود `status`.
  final String wire;
  final String label;

  static ReportStatus fromWire(Object? value) {
    for (final status in ReportStatus.values) {
      if (status.wire == value) return status;
    }
    return ReportStatus.pending;
  }
}
