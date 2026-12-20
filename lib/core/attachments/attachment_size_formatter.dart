import '../attachments/attachment_limits.dart';

/// حجم الملف بالعربي: «485 كيلو»، «12.0 ميجا»، «1.4 جيجا».
///
/// - نظام 1024 (ثنائي).
/// - أرقام غربية دايمًا، ومسافة غير قابلة للكسر بين الرقم والوحدة.
/// - الميجا والجيجا برقم عشري واحد ثابت (حتى .0).
/// - فوق السقف: تقريب لأعلى لرقم عشري واحد عشان «50.1 ميجا» تبان زيادة عن
///   50، مش «50.0» وهي أكبر من الحد.
abstract final class AttachmentSizeFormatter {
  static const String _nbsp = '\u00A0';

  static String format(int bytes) {
    if (bytes < 1024) return '1${_nbsp}كيلو';
    if (bytes < 1048576) {
      return '${(bytes / 1024).round()}${_nbsp}كيلو';
    }
    if (bytes < 1073741824) {
      final mb = bytes / 1048576;
      if (bytes > AttachmentLimits.maxBytes && mb < 50.05) {
        final ceiled = (mb * 10).ceil() / 10;
        return '${ceiled.toStringAsFixed(1)}${_nbsp}ميجا';
      }
      return '${mb.toStringAsFixed(1)}${_nbsp}ميجا';
    }
    final gb = bytes / 1073741824;
    return '${gb.toStringAsFixed(1)}${_nbsp}جيجا';
  }
}
