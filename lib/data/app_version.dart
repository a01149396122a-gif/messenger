import 'package:package_info_plus/package_info_plus.dart';

/// إصدار التطبيق المعروض في الواجهة — من مكان واحد.
///
/// قبل كده صف «إصدار التطبيق» في الإعدادات كان بيعرض `version` بس
/// (0.3.57)، وشاشة المساعدة بتعرض `version+build` (0.3.57+77)، فالرقمين
/// كانوا بيقولوا حاجتين مختلفين لنفس البناء. الشكل الموحّد: `0.3.57+77`.
class AppVersion {
  const AppVersion._();

  /// النسخة وقت البناء، بتتحقن من الـCI بـ`--dart-define=APP_VERSION=...`.
  /// لو مش محقونة، بنرجع لنفس رقم `pubspec.yaml` المكتوب هنا — والقيمة دي
  /// مربوطة بتست بيفشل لو اتنين منهم اختلفوا.
  static const String buildTime = String.fromEnvironment(
    'APP_VERSION',
    defaultValue: fallback,
  );

  /// مطابقة لسطر `version:` في pubspec.yaml.
  static const String fallback = '0.3.132+152';

  /// «0.3.132+152» — مش بترجع null أبدًا: أي تطبيق ليه رقم نسخة، و«غير
  /// متاح» في الإعدادات كانت بتبان كأن التطبيق ناقص.
  static Future<String> label() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isEmpty) return buildTime;
      final build = info.buildNumber;
      return build.isEmpty ? info.version : '${info.version}+$build';
    } catch (_) {
      return buildTime;
    }
  }
}
