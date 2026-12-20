/// نصوص المرفقات وحالات الرفع — مكان واحد بدل نصوص مكتوبة جوه الويدجتس.
///
/// (الترحيل الكامل لـ l10n/arb بند منفصل؛ دي ثوابت مصرية جاهزة للنقل.)
abstract final class AttachmentStrings {
  // ==== فوق الحد / نوع مش مدعوم ====
  static const String oversizeTitle = 'الملف كبير زيادة عن الحد';
  static const String unsupportedTitle = 'نوع الملف ده مش مدعوم';

  static String oversizeBody(String fileSize) =>
      'حجم الملف $fileSize والحد الأقصى هو 50 ميجا. '
      'اختار ملف أصغر عشان تقدر تبعته.';

  static String unsupportedBody(String ext) =>
      'الصيغة $ext مش بتتبعت هنا. '
      'جرّب صورة أو فيديو أو ملف PDF أو مستند أو ZIP.';

  static String skippedMany(int count) =>
      'تم تخطي $count ملف لأن حجمهم أكبر من 50 ميجا.';

  static const String pickAnother = 'اختار ملف تاني';
  static const String cancel = 'إلغاء';
  static const String ok = 'تمام';
  static const String cancelAll = 'إلغاء الكل';

  // ==== حالات الرفع ====
  static const String failedTitle = 'الملف ماتبعتش';
  static const String failedBody =
      'حصلت مشكلة وإحنا بنرفعه. اتأكد إن عندك مساحة ونت وجرّب تاني.';

  static const String offlineTitle = 'مفيش اتصال بالنت';
  static String offlineTrying(int attempt) =>
      'بنحاول نبعت الملف تاني لوحدنا ($attempt من 3)، أو اضغط لما النت يرجع.';
  static const String offlineGaveUp =
      'حاولنا 3 مرات ولسه مفيش نت. اتأكد من الشبكة وجرّب تاني.';

  static const String pausedTitle = 'الرفع واقف مؤقتًا';
  static String pausedBody(String uploadedSize, String totalSize) =>
      'مستنيين النت يرجع عشان نكمل من $uploadedSize من $totalSize.';

  static const String retry = 'حاول تاني';
  static const String delete = 'حذف';

  // ==== المعاينة وشريط التقدم ====
  static String dataWarning(String fileSize) =>
      'الملف $fileSize وده هيستهلك من الباقة. يفضّل الواي فاي.';

  static String progress(String percent, String uploaded, String total) =>
      '$percent% • $uploaded من $total';

  static const String cancelUpload = 'إلغاء رفع الملف';
  static const String cancelUploadDone = 'اتلغى رفع الملف';
  static const String resumeUpload = 'النت رجع، بنكمل رفع الملف…';
  static String resumeUploadMany(int count) =>
      'النت رجع، بنكمل رفع $count ملفات…';

  static const String largeSizeBadgeHint = 'ملف كبير';
}
