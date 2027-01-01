import '../../data/app_settings.dart';
import '../../design/numerals.dart';

/// سطر التوفير اللي بيتحط تحت صورة في الفقاعة، أو null لو مش مستاهل يظهر.
///
/// القاعدة: السطر بيظهر بس لما التوفير يعدّي [thresholdPercent] — أغلب
/// الصور المضغوطة بتوفر ٩٠٪+، لكن صورة أصلًا صغيرة أو WebP جاية من بره
/// ممكن توفر ١٠–٢٠٪، وسطر تحت كل صورة بيبقى زحمة مش معلومة.
String? imageSizeNote({
  required int size,
  required int originalSize,
  int thresholdPercent = 50,
  String Function(int bytes) format = AppSettings.formatBytes,
}) {
  if (size <= 0 || originalSize <= size) return null;
  final saved = ((1 - size / originalSize) * 100).round();
  if (saved <= thresholdPercent) return null;
  // النسبة بأرقام عربي-هندي زي باقي التطبيق — كانت $saved لاتيني
  // في سطر عربي («وفّرت 98٪»).
  return '${format(size)} بدل ${format(originalSize)} · وفّرت ${Ar.number(saved)}٪';
}

