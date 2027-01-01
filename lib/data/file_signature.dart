import 'dart:typed_data';

/// استنتاج نوع الملف من بايتاته الأولى.
///
/// السبب: مدير الملفات بيرجّع أحيانًا اسم من غير امتداد (`report` بدل
/// `report.pdf`) أو بامتداد غلط. قبل كده الملف كان بيترفض برسالة «النوع
/// مش مدعوم» رغم إنه PDF سليم. التوقيع (magic bytes) هو الحقيقة.
///
/// الدالة نقية ومن غير أي I/O عشان تتختبر على طول.

/// أقصى عدد بايتات بنقراها من أول الملف عشان نعرف نوعه.
const int signatureHeadBytes = 4096;

/// أقصى عدد بايتات من آخر الملف (ملفات zip بتخزّن فهرسها في الآخر).
const int signatureTailBytes = 4096;

/// امتدادات الملفات المسموحة زي ما بيعلنها الباكت، مربوطة بنوعها.
const Map<String, String> extensionForMime = <String, String>{
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
  'application/pdf': 'pdf',
  'text/plain': 'txt',
  'application/msword': 'doc',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
      'docx',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
  'audio/mpeg': 'mp3',
  'audio/mp4': 'm4a',
  'audio/aac': 'aac',
  'audio/ogg': 'ogg',
  'video/mp4': 'mp4',
  'video/quicktime': 'mov',
  'video/webm': 'webm',
};

/// نوع الملف من أول (وآخر) بايتات، أو null لو مش معروف.
///
/// [head] أول بايتات الملف، [tail] آخر بايتات (اختياري، بيفرّق بين
/// docx وxlsx لأن الاتنين zip).
String? mimeFromSignature(Uint8List head, {Uint8List? tail}) {
  if (head.isEmpty) return null;

  bool startsWith(List<int> bytes) {
    if (head.length < bytes.length) return false;
    for (var i = 0; i < bytes.length; i++) {
      if (head[i] != bytes[i]) return false;
    }
    return true;
  }

  // PDF: "%PDF"
  if (startsWith(const <int>[0x25, 0x50, 0x44, 0x46])) {
    return 'application/pdf';
  }
  // JPEG: FF D8 FF
  if (startsWith(const <int>[0xFF, 0xD8, 0xFF])) return 'image/jpeg';
  // PNG: 89 50 4E 47 0D 0A 1A 0A
  if (startsWith(const <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return 'image/png';
  }
  // GIF: "GIF8" — مسموح في الباكت (image/gif في media_limits)، فبيتبعت
  // بنوعه وامتداده والأنيميشن بيفضل شغال.
  if (startsWith(const <int>[0x47, 0x49, 0x46, 0x38])) return 'image/gif';
  // WebP: "RIFF" .... "WEBP"
  if (startsWith(const <int>[0x52, 0x49, 0x46, 0x46]) &&
      head.length >= 12 &&
      _asciiAt(head, 8, 'WEBP')) {
    return 'image/webp';
  }
  // Ogg: "OggS"
  if (startsWith(const <int>[0x4F, 0x67, 0x67, 0x53])) return 'audio/ogg';
  // EBML: "1A 45 DF A3" — بيشمل WebM وMatroska (.mkv). الفرق في
  // الـDocType جوه أول كام بايت، فبنقراه بدل ما نسمّي أي EBML webm.
  if (startsWith(const <int>[0x1A, 0x45, 0xDF, 0xA3])) {
    final int limit = head.length < 64 ? head.length : 64;
    final String header = String.fromCharCodes(head.sublist(0, limit));
    if (header.contains('webm')) return 'video/webm';
    // mkv مش في قايمة الباكت: بنرجّع null عشان يترفض برسالة واضحة.
    return null;
  }
  // MP3: "ID3" أو إطار MPEG (FF Ex/Fx)
  if (startsWith(const <int>[0x49, 0x44, 0x33])) return 'audio/mpeg';
  // BOM نص UTF-16: FF FE (LE) أو FE FF (BE) — قبل فحص إطار MPEG، وإلا
  // ملف نصي كان بيتقرا audio/mpeg لأن FF FE بيعدّي قناع الإطار.
  if (head.length >= 2 &&
      ((head[0] == 0xFF && head[1] == 0xFE) ||
          (head[0] == 0xFE && head[1] == 0xFF))) {
    return 'text/plain';
  }
  if (head.length >= 2 && head[0] == 0xFF && (head[1] & 0xE0) == 0xE0) {
    // ADTS (AAC) بيبدأ بـFFF1/FFF9، وMP3 بـFFFB/FFFA/FFF3/FFF2.
    final b = head[1];
    if (b == 0xF1 || b == 0xF9) return 'audio/aac';
    return 'audio/mpeg';
  }
  // MP4 / MOV / M4A: "ftyp" عند 4
  if (head.length >= 12 && _asciiAt(head, 4, 'ftyp')) {
    final brand = String.fromCharCodes(head.sublist(8, 12));
    if (brand == 'qt  ') return 'video/quicktime';
    if (brand.startsWith('M4A') || brand.startsWith('M4B')) return 'audio/mp4';
    // HEIC/HEIF/AVIF نفس عيلة ftyp: من غير التفرقة دي كانوا بيتقال
    // عليهم video/mp4 وبيتبعتوا كفيديو.
    const Set<String> heifBrands = <String>{
      'heic', 'heix', 'heim', 'heis', 'hevc', 'hevx', 'mif1', 'msf1',
    };
    if (brand == 'avif' || brand == 'avis') return 'image/avif';
    // الـcompatible brands (من offset 16، كل براند ٤ بايت) بتتقرا **قبل**
    // الحكم بـHEIC: AVIF كتير بيحط mif1 كبراند أساسي وavif في القايمة دي.
    for (var offset = 16; offset + 4 <= head.length; offset += 4) {
      final String compatible =
          String.fromCharCodes(head.sublist(offset, offset + 4));
      if (compatible == 'avif' || compatible == 'avis') return 'image/avif';
    }
    if (heifBrands.contains(brand)) return 'image/heic';
    return 'video/mp4';
  }
  // ZIP: docx/xlsx (الاتنين zip، والفرق في محتواهم)
  if (startsWith(const <int>[0x50, 0x4B, 0x03, 0x04])) {
    if (_containsAscii(head, 'xl/') || (tail != null && _containsAscii(tail, 'xl/'))) {
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    }
    if (_containsAscii(head, 'word/') ||
        (tail != null && _containsAscii(tail, 'word/'))) {
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    }
    return null;
  }
  // OLE (Word/Excel القديم): D0 CF 11 E0
  if (startsWith(const <int>[0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])) {
    // الباكت بيسمح بـdoc بس من عيلة OLE.
    return 'application/msword';
  }
  return null;
}

bool _asciiAt(Uint8List bytes, int offset, String text) {
  if (bytes.length < offset + text.length) return false;
  for (var i = 0; i < text.length; i++) {
    if (bytes[offset + i] != text.codeUnitAt(i)) return false;
  }
  return true;
}

bool _containsAscii(Uint8List bytes, String text) {
  if (text.isEmpty || bytes.length < text.length) return false;
  final first = text.codeUnitAt(0);
  for (var i = 0; i <= bytes.length - text.length; i++) {
    if (bytes[i] != first) continue;
    if (_asciiAt(bytes, i, text)) return true;
  }
  return false;
}
