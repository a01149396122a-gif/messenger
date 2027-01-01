/// نسخة جديدة متاحة على السيرفر.
///
/// التطبيق مش على متجر، فالتحديث بيتم جوه التطبيق: بننزّل نفس ملف الـAPK
/// اللي على صفحة الإصدارات، ونتأكد من حجمه وبصمته قبل ما نسلّمه لمثبّت
/// أندرويد. الموديل ده هو اللي بيتنقل بين خدمة القراءة والواجهة.
library;

/// منين عرفنا الحجم والبصمة اللي المفروض تكون في الملف.
enum UpdateVerificationSource {
  /// أعمدة في `app_config` (`download_sha256` / `download_size`).
  config,

  /// بيانات الأصل نفسه من GitHub (digest/size) — متاحة من غير أي تعديل
  /// على قاعدة البيانات.
  github,

  /// ملف `manifest.json` جنب الـAPK في نفس الإصدار.
  manifest,

  /// مفيش مصدر: التطبيق مش هيعرض تنزيل من غير ما يقدر يتحقق.
  none,
}

/// بيانات التحقق المتوقعة للملف.
class UpdateVerification {
  const UpdateVerification({
    required this.source,
    this.sizeBytes,
    this.sha256,
  });

  const UpdateVerification.none()
      : source = UpdateVerificationSource.none,
        sizeBytes = null,
        sha256 = null;

  final UpdateVerificationSource source;
  final int? sizeBytes;

  /// بصمة SHA-256 بحروف صغيرة، أو `null` لو مش منشورة.
  final String? sha256;

  bool get hasSize => sizeBytes != null && sizeBytes! > 0;
  bool get hasHash => sha256 != null && sha256!.length == 64;

  /// نقدر نعرض تنزيل بس لو عندنا على الأقل بصمة أو حجم منشور.
  bool get usable => hasHash || hasSize;
}

/// نسخة متاحة للتنزيل.
class AppUpdate {
  const AppUpdate({
    required this.build,
    required this.version,
    required this.downloadUrl,
    required this.notes,
    required this.minSupportedBuild,
    required this.verification,
  });

  /// رقم البناء المنشور (نفس `latest_build`).
  final int build;

  /// رقم النسخة المعروض، زي `0.3.130` — ممكن يكون فاضي.
  final String version;

  final Uri downloadUrl;
  final String notes;
  final int minSupportedBuild;
  final UpdateVerification verification;

  /// النسخة المثبتة دي مش مسموحة خلاص ومحتاجة تحديث قبل ما تكمل.
  bool blocksInstalled(int installedBuild) =>
      installedBuild < minSupportedBuild && downloadUrl.toString().isNotEmpty;

  /// الملف جاهز للتحقق الكامل (بصمة منشورة).
  bool get verifiable => verification.hasHash;
}
