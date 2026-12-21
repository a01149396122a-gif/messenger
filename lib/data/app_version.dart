import 'package:package_info_plus/package_info_plus.dart';

/// إصدار التطبيق المعروض في الواجهة — من مكان واحد.
///
/// قبل كده صف «إصدار التطبيق» في الإعدادات كان بيعرض `version` بس
/// (0.3.57)، وشاشة المساعدة بتعرض `version+build` (0.3.57+77)، فالرقمين
/// كانوا بيقولوا حاجتين مختلفين لنفس البناء. الشكل الموحّد: `0.3.57+77`.
class AppVersion {
  const AppVersion._();

  /// «0.3.57+77» أو `null` لو مقدرناش نقرا بيانات الحزمة.
  static Future<String?> label() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isEmpty) return null;
      final build = info.buildNumber;
      return build.isEmpty ? info.version : '${info.version}+$build';
    } catch (_) {
      return null;
    }
  }
}
