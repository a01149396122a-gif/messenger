import 'package:package_info_plus/package_info_plus.dart';

/// إصدار التطبيق المعروض في الواجهة — من مكان واحد.
///
/// قبل كده صف «إصدار التطبيق» في الإعدادات كان بيعرض `version` بس
/// (0.3.57)، وشاشة المساعدة بتعرض `version+build` (0.3.57+77)، فالرقمين
/// كانوا بيقولوا حاجتين مختلفين لنفس البناء. الشكل الموحّد: `0.3.57+77`.
class AppVersion {
  const AppVersion._();

  /// رقم البناء من الحزمة، بعد [warmUp]. قبل كده بيرجع اللي اتمرر وقت
  /// البناء (وغالبًا صفر لأن مفيش `--dart-define`).
  ///
  /// ليه: `client_error_logs` كان بيبعت `app_build: 0` في كل صف، فمستحيل
  /// نعرف الخطأ ده من أي نسخة — وده اللي خلّى عيب زي «التحويل بايظ» يقعد
  /// أيام من غير ما حد يربطه ببناء.
  static int get buildNumber =>
      _build ?? const int.fromEnvironment('APP_BUILD', defaultValue: 0);

  static int? _build;

  /// بيقرا رقم البناء من الحزمة مرة واحدة. بيتنادى من إقلاع التطبيق.
  static Future<void> warmUp() async {
    try {
      final PackageInfo info = await PackageInfo.fromPlatform();
      final int? parsed = int.tryParse(info.buildNumber);
      if (parsed != null && parsed > 0) _build = parsed;
    } catch (_) {
      // مش حرج: بنرجع للاحتياطي.
    }
  }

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
