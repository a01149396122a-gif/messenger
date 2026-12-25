import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/models/content_report.dart';

/// قراءة البلاغات وتغيير حالتها — للمراجعين بس.
///
/// كل حاجة بتمشي عبر RPC واحد (`admin_reports_feed` /
/// `admin_set_report_status` من `patch_136`) عشان السيرفر يتحقق من
/// `is_app_staff()` بنفسه، والتطبيق مايقراش جداول مش بتاعته.
abstract class ReportsRepository {
  /// هل المستخدم الحالي من فريق المراجعة؟
  ///
  /// بيرجع `false` لو الدالة لسه ما اتنشرتش أو الاستعلام فشل — الصف في
  /// الإعدادات مايظهرش، وده مش خطأ.
  Future<bool> isReviewer();

  Future<List<ContentReport>> load({String? kind, ReportStatus? status});

  Future<void> setStatus(String reportId, ReportStatus status);
}

class SupabaseReportsRepository implements ReportsRepository {
  SupabaseReportsRepository({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<bool> isReviewer() async {
    try {
      final result = await _client.rpc('is_app_staff');
      return result == true;
    } catch (_) {
      // الدالة مش منشورة أو مفيش جلسة: مش مراجع.
      return false;
    }
  }

  @override
  Future<List<ContentReport>> load({String? kind, ReportStatus? status}) async {
    final rows = await _client.rpc('admin_reports_feed', params: <String, Object?>{
      'p_kind': kind,
      'p_status': status?.wire,
      'p_limit': 100,
    });
    if (rows is! List) return const <ContentReport>[];
    return rows.map(ContentReport.fromJson).whereType<ContentReport>().toList();
  }

  @override
  Future<void> setStatus(String reportId, ReportStatus status) async {
    await _client.rpc('admin_set_report_status', params: <String, Object?>{
      'p_report': reportId,
      'p_status': status.wire,
    });
  }
}
