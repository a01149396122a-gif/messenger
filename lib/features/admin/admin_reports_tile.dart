import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/chat_repository.dart';
import '../settings/settings_widgets.dart';
import 'reports_repository.dart';
import 'reports_review_screen.dart';

/// صف «البلاغات» في الإعدادات — بيظهر للمراجعين بس.
///
/// الفحص بيحصل مرة واحدة عند أول بناء: `is_app_staff()` على السيرفر.
/// لو الدالة لسه ما اتنشرتش أو الاستعلام فشل → الصف مايظهرش (مفيش خطأ
/// ولا صف بيفتح على الفاضي).
///
/// الصف في ملفه لوحده عشان `settings_screen.dart` ياخده بسطر واحد.
class AdminReportsTile extends StatefulWidget {
  const AdminReportsTile({
    super.key,
    required this.chat,
    this.reports,
    this.checker,
  });

  final ChatRepository chat;

  /// ريبو البلاغات — بيتحقن في التست.
  final ReportsRepository? reports;

  /// فحص الصلاحية — بيتحقن في التست بدل الشبكة.
  final Future<bool> Function()? checker;

  @override
  State<AdminReportsTile> createState() => _AdminReportsTileState();
}

class _AdminReportsTileState extends State<AdminReportsTile> {
  late final ReportsRepository _reports =
      widget.reports ?? SupabaseReportsRepository();
  bool _isReviewer = false;
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    bool allowed;
    try {
      allowed = await (widget.checker?.call() ?? _reports.isReviewer());
    } catch (_) {
      allowed = false;
    }
    if (!mounted) return;
    setState(() {
      _isReviewer = allowed;
      _checked = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_checked || !_isReviewer) return const SizedBox.shrink();
    return SettingsTile(
      icon: Icons.flag_outlined,
      title: 'البلاغات',
      subtitle: 'مراجعة بلاغات المستخدمين',
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReportsReviewScreen(
            reports: _reports,
            chat: widget.chat,
          ),
        ),
      ),
    );
  }
}
