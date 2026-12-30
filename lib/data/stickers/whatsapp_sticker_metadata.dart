// قراءة بيانات حزمة ملصقات واتساب من داخل ملف .webp
// RIFF chunk "EXIF" -> TIFF tag 0x5741 ("WA") -> JSON UTF-8
// بدون أي مكتبات خارجية.
//
// ملاحظة: واتساب لا تنشر مواصفة رسمية. الكود متسامح عن قصد:
// - يدور على chunk "EXIF" في أي موضع (لا إزاحة ثابتة)
// - يدعم MM (big-endian) و II (little-endian)
// - يدعم وجود/غياب البادئة "Exif\0\0"
// - يتحقق من نوع الحقل (BYTE/ASCII/UNDEFINED)
// - يتخطى الإدخالات التالفة ويكمل بدل ما يوقف
// - يرجع null بأمان لو مفيش بيانات

import 'dart:convert';
import 'dart:typed_data';

class WhatsAppStickerMetadata {
  final String? packId;
  final String? packName;
  final String? publisher;
  final List<String> emojis;
  final String? soundSha256;
  final Map<String, dynamic> raw;

  const WhatsAppStickerMetadata({
    this.packId,
    this.packName,
    this.publisher,
    this.emojis = const [],
    this.soundSha256,
    required this.raw,
  });

  /// مفتاح التجميع: الاسم + الناشر.
  /// لا تجمع بالـ packId وحده — كثير من الأدوات تولّد id عشوائي لكل ملصق.
  String? get groupingKey {
    final n = packName;
    final p = publisher;
    if (n == null && p == null) return null;
    return '${n ?? ''}\u0000${p ?? ''}';
  }

  factory WhatsAppStickerMetadata.fromJson(Map<String, dynamic> json) {
    final rawEmojis = json['emojis'];
    final emojis = rawEmojis is List
        ? rawEmojis
            .whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    return WhatsAppStickerMetadata(
      packId: _nonEmptyString(json['sticker-pack-id']),
      packName: _nonEmptyString(json['sticker-pack-name']),
      publisher: _nonEmptyString(json['sticker-pack-publisher']),
      emojis: emojis,
      soundSha256: _nonEmptyString(json['sound-sha256']),
      raw: Map<String, dynamic>.unmodifiable(json),
    );
  }
}

String? _nonEmptyString(dynamic value) {
  if (value == null) return null;
  final s = value.toString().trim();
  return s.isEmpty ? null : s;
}

/// يرجع null إذا كان الملف ليس WebP أو لا يحتوي على EXIF/tag 0x5741.
WhatsAppStickerMetadata? readWhatsAppStickerMetadata(Uint8List bytes) {
  if (bytes.length < 12) return null;
  final bd = ByteData.sublistView(bytes);

  if (!_matchesAscii(bytes, 0, 'RIFF') || !_matchesAscii(bytes, 8, 'WEBP')) {
    return null;
  }

  var offset = 12;
  while (offset + 8 <= bytes.length) {
    final isExif = _matchesAscii(bytes, offset, 'EXIF');
    final chunkSize = bd.getUint32(offset + 4, Endian.little);
    final dataStart = offset + 8;
    final dataEnd = dataStart + chunkSize;

    if (dataEnd > bytes.length) return null;

    if (isExif) {
      final exifPayload = Uint8List.sublistView(bytes, dataStart, dataEnd);
      final jsonMap = _parseExifTag5741(exifPayload);
      if (jsonMap != null) {
        return WhatsAppStickerMetadata.fromJson(jsonMap);
      }
    }

    // حشو RIFF: حجم فردي => بايت حشو
    offset = dataEnd + (chunkSize.isOdd ? 1 : 0);
  }

  return null;
}

Map<String, dynamic>? _parseExifTag5741(Uint8List exif) {
  var tiffStart = 0;
  if (exif.length >= 6 &&
      exif[0] == 0x45 && // E
      exif[1] == 0x78 && // x
      exif[2] == 0x69 && // i
      exif[3] == 0x66 && // f
      exif[4] == 0x00 &&
      exif[5] == 0x00) {
    tiffStart = 6;
  }

  if (tiffStart + 8 > exif.length) return null;
  final bd = ByteData.sublistView(exif);

  final b0 = exif[tiffStart];
  final b1 = exif[tiffStart + 1];
  final Endian endian;
  if (b0 == 0x49 && b1 == 0x49) {
    endian = Endian.little;
  } else if (b0 == 0x4D && b1 == 0x4D) {
    endian = Endian.big;
  } else {
    return null;
  }

  final magic = bd.getUint16(tiffStart + 2, endian);
  if (magic != 0x002A) return null;

  final ifdRelOffset = bd.getUint32(tiffStart + 4, endian);
  if (ifdRelOffset < 8) return null;
  final ifdPos = tiffStart + ifdRelOffset;
  if (ifdPos + 2 > exif.length) return null;

  final entryCount = bd.getUint16(ifdPos, endian);

  for (var i = 0; i < entryCount; i++) {
    final entryPos = ifdPos + 2 + (i * 12);
    if (entryPos + 12 > exif.length) break;

    final tag = bd.getUint16(entryPos, endian);
    final type = bd.getUint16(entryPos + 2, endian);
    final count = bd.getUint32(entryPos + 4, endian);

    // أنواع 1-بايت فقط: BYTE(1) / ASCII(2) / UNDEFINED(7)
    if (tag != 0x5741 || count == 0) continue;
    if (type != 1 && type != 2 && type != 7) continue;

    final valueStart = count <= 4
        ? entryPos + 8
        : tiffStart + bd.getUint32(entryPos + 8, endian);

    if (valueStart + count > exif.length) continue;

    final payloadBytes =
        Uint8List.sublistView(exif, valueStart, valueStart + count);
    var trimmedEnd = payloadBytes.length;
    while (trimmedEnd > 0 && payloadBytes[trimmedEnd - 1] == 0) {
      trimmedEnd--;
    }
    if (trimmedEnd == 0) continue;

    try {
      final text = utf8
          .decode(
            Uint8List.sublistView(payloadBytes, 0, trimmedEnd),
            allowMalformed: true,
          )
          .trim();
      final decoded = jsonDecode(text);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
    } catch (_) {
      // إدخال تالف: كمّل بدل ما توقف
      continue;
    }
  }

  return null;
}

bool _matchesAscii(Uint8List bytes, int offset, String target) {
  if (offset + target.length > bytes.length) return false;
  for (var i = 0; i < target.length; i++) {
    if (bytes[offset + i] != target.codeUnitAt(i)) return false;
  }
  return true;
}
