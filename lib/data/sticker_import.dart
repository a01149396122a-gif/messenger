import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../design/numerals.dart';

/// من واتساب Help Center (https://faq.whatsapp.com/4148445205479237/?cms_platform=android
/// وhttps://faq.whatsapp.com/1056840314992666/?cms_platform=android)، 2026-12-29.
const int stickerRequiredSide = 512;
const int stickerMaxBytes = 100000;

/// حد الملصق المتحرك: واتساب بيسمح للمتحرك لحد ٥٠٠ كيلوبايت (والثابت
/// ١٠٠ كيلوبايت). الرقم الواحد للحالتين كان بيرفض أغلب حزم السوق
/// المتحركة قبل أي رفع، وهي حزم سليمة.
const int stickerAnimatedMaxBytes = 500 * 1024;

/// الحد اللي بيتطبق على الملف حسب نوعه — النوع من الـWebP نفسه، مش من
/// اسم الملف ولا من إعداد المستخدم.
int stickerMaxBytesFor({required bool animated}) =>
    animated ? stickerAnimatedMaxBytes : stickerMaxBytes;

/// حدود أيقونة الحزمة الثابتة من واتساب Help Center
/// (https://faq.whatsapp.com/4148445205479237/?cms_platform=android)، 2026-12-29.
const int stickerTrayRequiredSide = 96;
const int stickerTrayMaxBytes = 50000;

/// تحقق منفصل لأيقونة الحزمة؛ مش بتتطبق عليها قيود جسم الملصق.
bool validateStickerTray({required Uint8List bytes, required int size}) {
  if (size <= 0 || bytes.isEmpty || size >= stickerTrayMaxBytes) return false;
  final info = parseWebpHeader(bytes);
  return info?.width == stickerTrayRequiredSide &&
      info?.height == stickerTrayRequiredSide;
}

/// أقصى طول لاسم الباكت (قيد `sticker_pack_name_len` في الداتابيز).
const int stickerPackNameMaxLength = 60;

/// أقصى عدد ملصقات في الحزمة الواحدة عند الاستيراد.
///
/// الحد مش تقني (الباكت بيستحمل أكتر)، لكن الرفع واحد ورا التاني: ١٢٠
/// ملصق × نص ميجا أسوأ حالة = ٦٠ ميجا رفع على شبكة موبايل، وده أطول من
/// إن المستخدم يستنى. اللي عنده أكتر يقسمهم حزمتين.
const int stickerMaxPackFiles = 120;

/// رسالة الحزمة الكبيرة، أو null لو العدد مسموح.
String? packSizeError(int count) {
  if (count <= stickerMaxPackFiles) return null;
  return 'الحزمة كبيرة: ${Ar.number(count)} ملف. أقصى عدد '
      '${Ar.number(stickerMaxPackFiles)} ملصق في الحزمة الواحدة — '
      'قسّمها حزمتين وارفع كل واحدة لوحدها.';
}

/// سبب رفض ملف. كل ملف بيترفض بيتحسب بواحد من دول، والعدّاد بيوصل
/// للمستخدم في الآخر مقسوم على السبب — مش رقم واحد مبهم.
enum StickerRejectReason {
  empty,
  notWebp,
  tooLarge,
  tooBig,
  unreadable,
  uploadFailed,
}

extension StickerRejectReasonText on StickerRejectReason {
  String get arabic => switch (this) {
        StickerRejectReason.empty => 'الملف فاضي',
        StickerRejectReason.notWebp => 'مش WebP (البصمة مش RIFF/WEBP)',
        StickerRejectReason.tooLarge =>
          'حجم الملصق أكبر من المسموح (١٠٠ كيلوبايت للثابت، '
              '٥٠٠ كيلوبايت للمتحرك)',
        StickerRejectReason.tooBig =>
          'مقاس الملصق لازم يكون ٥١٢×٥١٢ بكسل بالظبط',
        StickerRejectReason.unreadable => 'الملف مش مقروء',
        StickerRejectReason.uploadFailed => 'الرفع فشل',
      };
}

/// أبعاد ملصق مقروءة من الهيدر نفسه، مش من امتداد الملف.
class WebpInfo {
  const WebpInfo({
    required this.width,
    required this.height,
    this.animated = false,
  });

  final int width;
  final int height;
  final bool animated;
}

/// نتيجة التحقق من ملف واحد.
class StickerValidation {
  const StickerValidation._({this.reason, this.width, this.height});

  const StickerValidation.ok(int width, int height)
      : this._(width: width, height: height);

  const StickerValidation.rejected(StickerRejectReason reason)
      : this._(reason: reason);

  /// null معناها الملف عدّى.
  final StickerRejectReason? reason;
  final int? width;
  final int? height;

  bool get passed => reason == null;
}

bool _tag(Uint8List bytes, int offset, String tag) {
  if (offset + tag.length > bytes.length) return false;
  for (var i = 0; i < tag.length; i++) {
    if (bytes[offset + i] != tag.codeUnitAt(i)) return false;
  }
  return true;
}

/// بيقرا أبعاد WebP من أول 30 بايت في الملف.
///
/// بيغطي التلاتة اللي WebP بيتكتب بيهم:
///   * `VP8 `  — ضغط بفقد (lossy)
///   * `VP8L`  — ضغط من غير فقد (lossless)
///   * `VP8X`  — الممتد (شفافية / متحرك)
///
/// بيرجع null لو الملف مش WebP أصلاً أو الهيدر مقطوع.
WebpInfo? parseWebpHeader(Uint8List bytes) {
  if (bytes.length < 30) return null;
  if (!_tag(bytes, 0, 'RIFF')) return null;
  if (!_tag(bytes, 8, 'WEBP')) return null;

  final chunk = String.fromCharCodes(bytes.sublist(12, 16));
  switch (chunk) {
    case 'VP8 ':
      // 3 بايت frame tag + 3 بايت start code (9D 01 2A) وبعدهم العرض والطول.
      if (bytes[23] != 0x9D || bytes[24] != 0x01 || bytes[25] != 0x2A) {
        return null;
      }
      final width = (bytes[26] | (bytes[27] << 8)) & 0x3FFF;
      final height = (bytes[28] | (bytes[29] << 8)) & 0x3FFF;
      if (width == 0 || height == 0) return null;
      return WebpInfo(width: width, height: height);
    case 'VP8L':
      if (bytes[20] != 0x2F) return null;
      final bits =
          bytes[21] | (bytes[22] << 8) | (bytes[23] << 16) | (bytes[24] << 24);
      final width = (bits & 0x3FFF) + 1;
      final height = ((bits >> 14) & 0x3FFF) + 1;
      return WebpInfo(width: width, height: height);
    case 'VP8X':
      final flags = bytes[20];
      final width = (bytes[24] | (bytes[25] << 8) | (bytes[26] << 16)) + 1;
      final height = (bytes[27] | (bytes[28] << 8) | (bytes[29] << 16)) + 1;
      return WebpInfo(
        width: width,
        height: height,
        animated: (flags & 0x02) != 0,
      );
  }
  return null;
}

/// التحقق اللي بيحصل قبل أي رفع: البصمة، الحجم، وأقصى بعد.
///
/// الترتيب مقصود: الهوية الأول (هل ده WebP فعلاً)، وبعدين الحجم (رخيص)،
/// وبعدين الأبعاد. ملف بيخالف أكتر من حاجة بيتحسب بأول سبب بيقابله.
StickerValidation validateSticker({
  required Uint8List bytes,
  required int size,
}) {
  if (size <= 0 || bytes.isEmpty) {
    return const StickerValidation.rejected(StickerRejectReason.empty);
  }
  final info = parseWebpHeader(bytes);
  if (info == null) {
    return const StickerValidation.rejected(StickerRejectReason.notWebp);
  }
  if (size >= stickerMaxBytesFor(animated: info.animated)) {
    return const StickerValidation.rejected(StickerRejectReason.tooLarge);
  }
  if (info.width != stickerRequiredSide || info.height != stickerRequiredSide) {
    return const StickerValidation.rejected(StickerRejectReason.tooBig);
  }
  return StickerValidation.ok(info.width, info.height);
}

bool _isDigit(int code) => code >= 0x30 && code <= 0x39;

/// ترتيب طبيعي: `sticker2` قبل `sticker10`، مش العكس.
int naturalCompare(String a, String b) {
  final left = a.toLowerCase();
  final right = b.toLowerCase();
  var i = 0;
  var j = 0;
  while (i < left.length && j < right.length) {
    final ca = left.codeUnitAt(i);
    final cb = right.codeUnitAt(j);
    if (_isDigit(ca) && _isDigit(cb)) {
      final startI = i;
      final startJ = j;
      while (i < left.length && _isDigit(left.codeUnitAt(i))) {
        i++;
      }
      while (j < right.length && _isDigit(right.codeUnitAt(j))) {
        j++;
      }
      final na =
          left.substring(startI, i).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      final nb =
          right.substring(startJ, j).replaceFirst(RegExp(r'^0+(?=\d)'), '');
      if (na.length != nb.length) return na.length - nb.length;
      final byValue = na.compareTo(nb);
      if (byValue != 0) return byValue;
    } else {
      if (ca != cb) return ca - cb;
      i++;
      j++;
    }
  }
  return (left.length - i) - (right.length - j);
}

/// اسم الملف جوه الباكت: من غير امتداد، وبحروف إنجليزية وأرقام وشرطة بس.
///
/// المسار هو هوية الملصق، فالأسماء العربية أو اللي فيها مسافات بتتحول
/// لاسم ثابت، والتكرار بيتفرّق برقم في الآخر.
String stickerFileBase(String originalName) {
  var name = originalName.replaceAll('\\', '/');
  final slash = name.lastIndexOf('/');
  if (slash >= 0) name = name.substring(slash + 1);
  final dot = name.lastIndexOf('.');
  if (dot > 0) name = name.substring(0, dot);
  final safe = name
      .replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
  return safe.isEmpty ? 'sticker' : safe;
}

/// أسماء نهائية للملفات، من غير تعارض (patch_023 فيه `unique (path)`).
///
/// [reserved] أسماء محجوزة قبل الملصقات — استيراد حزمة واتساب بيحجز
/// `tray` عشان أيقونة الحزمة، وإلا ملصق اسمه `tray` كان هيدوس على مسار
/// الأيقونة (وفيه `unique (path)` في patch_023 كان هيرفض الرفع).
List<String> stickerFileNames(
  Iterable<String> originalNames, {
  Iterable<String> reserved = const <String>[],
}) {
  final used = <String>{for (final name in reserved) name.toLowerCase()};
  final out = <String>[];
  for (final original in originalNames) {
    final base = stickerFileBase(original);
    var candidate = base;
    var n = 2;
    while (!used.add(candidate.toLowerCase())) {
      candidate = '${base}_$n';
      n++;
    }
    out.add(candidate);
  }
  return out;
}

/// مسار الرفع: `<uid>/<pack_id>/<file>.webp`.
///
/// عمق مجلدين بالظبط، وأول مجلد هو المستخدم — ده اللي سياسة التخزين
/// في patch_023 بتتحقق منه (`storage.foldername` بيرجع {uid, pack}).
String stickerPath({
  required String uid,
  required String packId,
  required String fileName,
}) =>
    '$uid/$packId/$fileName.webp';

/// اسم الباكت زي ما هو مظبوط على قيد الداتابيز (1..60).
String normalizePackName(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.length <= stickerPackNameMaxLength) return trimmed;
  return trimmed.substring(0, stickerPackNameMaxLength).trim();
}

/// الرسالة النهائية: «اتضاف X ملصق، واترفض Y» وبعدها الأسباب.
String importSummary({
  required int added,
  required int rejected,
  required Map<StickerRejectReason, int> reasons,
}) {
  // الأرقام عربية-هندية زي باقي التطبيق (Ar.number)، مش لاتينية.
  final head = 'اتضاف ${Ar.number(added)} ملصق، واترفض ${Ar.number(rejected)}';
  if (rejected <= 0) return head;
  final lines = <String>[];
  for (final reason in StickerRejectReason.values) {
    final count = reasons[reason] ?? 0;
    if (count <= 0) continue;
    lines.add('• ${reason.arabic}: ${Ar.number(count)}');
  }
  if (lines.isEmpty) return head;
  return '$head\n${lines.join('\n')}';
}

/// بصمة محتوى الملف (SHA-256) بصيغة hex.
///
/// بتُستخدم لمنع التكرار: نفس الملصق لو اتستورد مرتين (نفس المجلد أو حزمة
/// فيها الملصق ده) بيتحسب مرة واحدة، بدل ما المستخدم يلاقي نسختين.
String stickerContentHash(Uint8List bytes) => sha256.convert(bytes).toString();
