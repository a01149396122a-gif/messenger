/// حدود المرفقات في مكان واحد.
///
/// ملاحظة مهمة: السقف اللي المواصفة طالباه 50 ميجا (52,428,800 بايت) لسه
/// **مش مطبّق على السيرفر**: الباكت `chat-media` مسجّل عليه
/// `file_size_limit = 10485760` (10 ميجا)، فأي ملف بين 10 و50 ميجا بيترفض
/// من التخزين نفسه. الثوابت هنا جاهزة، والتفعيل الفعلي مستني رفع السقف على
/// الباك اند.
abstract final class AttachmentLimits {
  /// 50 ميجا (MiB) — السقف المطلوب في المواصفة.
  static const int maxBytes = 52428800; // 50 * 1024 * 1024

  /// من هنا وطالع بيظهر تحذير الحجم (شارة + تحذير داتا على الموبايل).
  static const int largeFileWarningBytes = 10485760; // 10 * 1024 * 1024

  /// حجم الجزء في الرفع المجزّأ.
  static const int chunkSizeBytes = 1048576; // 1 MiB

  /// السقف الحالي المفعّل على التخزين (لحد ما الباك اند يرفعه لـ 50).
  static const int currentStorageLimitBytes = 10485760;

  /// الامتدادات المسموحة (حروف صغيرة، من غير نقطة).
  static const List<String> allowedExtensions = <String>[
    'jpg',
    'jpeg',
    'png',
    'webp',
    'heic',
    'mp4',
    'mov',
    'pdf',
    'doc',
    'docx',
    'xls',
    'xlsx',
    'ppt',
    'pptx',
    'txt',
    'zip',
  ];

  static bool isAllowedExtension(String name) {
    final dot = name.lastIndexOf('.');
    if (dot < 0 || dot == name.length - 1) return false;
    return allowedExtensions.contains(name.substring(dot + 1).toLowerCase());
  }
}
