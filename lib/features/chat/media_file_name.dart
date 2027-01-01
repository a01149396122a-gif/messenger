/// اسم الملف اللي بيتحفظ أو بيتشارك للميديا.
///
/// الأولوية: الاسم الأصلي اللي اتبعت مع الرسالة (`metadata.name`)، وبعده
/// تعليق الصورة، وأخيرًا اسم التخزين. اسم التخزين زي
/// `1798316838899_0_gnp1re2z44.png` — عشوائي ومش مفهوم للمستخدم، وكان
/// دايمًا اللي بيتحفظ على الجهاز.
String mediaFileNameFor({
  required String path,
  String? attachmentName,
  String? caption,
}) {
  final String raw = path.split('/').last;
  final String ext = raw.contains('.') ? '.${raw.split('.').last}' : '.jpg';

  String tidy(String value) {
    final String cleaned = value
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.isEmpty) return '';
    return cleaned.length > 60 ? cleaned.substring(0, 60).trim() : cleaned;
  }

  final String named = tidy(attachmentName ?? '');
  if (named.isNotEmpty) {
    return named.contains('.') ? named : '$named$ext';
  }
  final String text = tidy(caption ?? '');
  if (text.isNotEmpty) {
    return text.contains('.') ? text : '$text$ext';
  }
  return raw.contains('.') ? raw : '$raw$ext';
}
