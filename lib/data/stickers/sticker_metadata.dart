// WhatsApp-style sticker pack metadata inside a .webp file.
//
// Layout: RIFF/WEBP -> chunk "EXIF" -> TIFF header -> IFD0 tag 0x5741 -> UTF-8 JSON
// Source: the writer in whatsapp-web.js (src/util/Util.js).
// This is NOT an official WhatsApp specification.
import 'dart:convert';
import 'dart:typed_data';

class StickerPackInfo {
  const StickerPackInfo({
    this.id,
    this.name,
    this.publisher,
    this.emojis = const [],
  });

  final String? id;
  final String? name;
  final String? publisher;
  final List<String> emojis;

  /// Grouping key, or null for "uncategorised".
  /// Name + publisher come first: some writers give every sticker a random id.
  String? get groupKey {
    if (name != null) return 'n:$name\u0000${publisher ?? ''}';
    if (id != null) return 'i:$id';
    return null;
  }
}

/// Returns null if the file has no readable sticker metadata.
StickerPackInfo? readStickerPackInfo(Uint8List webp) {
  final exif = _exifChunk(webp);
  if (exif == null) return null;
  final raw = _stickerJsonBytes(exif);
  if (raw == null) return null;

  final Object? decoded;
  try {
    decoded = jsonDecode(utf8.decode(raw).replaceAll('\u0000', ''));
  } on FormatException {
    return null;
  }
  if (decoded is! Map) return null;
  final map = decoded;

  String? text(String key) {
    final value = map[key];
    if (value is! String || value.trim().isEmpty) return null;
    return value.trim();
  }

  final emojis = map['emojis'];
  return StickerPackInfo(
    id: text('sticker-pack-id'),
    name: text('sticker-pack-name'),
    publisher: text('sticker-pack-publisher'),
    emojis: emojis is List ? emojis.whereType<String>().toList() : const [],
  );
}

String _fourCc(Uint8List bytes, int at) =>
    String.fromCharCodes(bytes, at, at + 4);

/// Walks the RIFF chunks and returns the payload of "EXIF".
Uint8List? _exifChunk(Uint8List bytes) {
  if (bytes.length < 12 ||
      _fourCc(bytes, 0) != 'RIFF' ||
      _fourCc(bytes, 8) != 'WEBP') {
    return null;
  }
  final data = ByteData.sublistView(bytes);
  var pos = 12;
  while (pos + 8 <= bytes.length) {
    final size = data.getUint32(pos + 4, Endian.little);
    final start = pos + 8;
    if (size > bytes.length - start) return null; // truncated file
    if (_fourCc(bytes, pos) == 'EXIF') {
      return Uint8List.sublistView(bytes, start, start + size);
    }
    pos = start + size + (size & 1); // chunks are padded to an even size
  }
  return null;
}

/// Finds tag 0x5741 in IFD0. Parsed by hand: the common writer produces a
/// minimal TIFF (no "next IFD" field), so follow the entry's own offset.
Uint8List? _stickerJsonBytes(Uint8List exif) {
  var tiff = exif;
  // Some writers prepend "Exif\0\0" before the TIFF header.
  if (tiff.length >= 6 && _fourCc(tiff, 0) == 'Exif') {
    tiff = Uint8List.sublistView(tiff, 6);
  }
  if (tiff.length < 8) return null;

  final Endian endian;
  if (tiff[0] == 0x49 && tiff[1] == 0x49) {
    endian = Endian.little;
  } else if (tiff[0] == 0x4D && tiff[1] == 0x4D) {
    endian = Endian.big;
  } else {
    return null;
  }

  final data = ByteData.sublistView(tiff);
  if (data.getUint16(2, endian) != 42) return null;
  final ifd = data.getUint32(4, endian);
  if (ifd + 2 > tiff.length) return null;

  final entries = data.getUint16(ifd, endian);
  for (var i = 0; i < entries; i++) {
    final entry = ifd + 2 + i * 12;
    if (entry + 12 > tiff.length) return null;
    if (data.getUint16(entry, endian) != 0x5741) continue;

    final count = data.getUint32(entry + 4, endian);
    final offset = data.getUint32(entry + 8, endian);
    if (offset > tiff.length || count > tiff.length - offset) return null;
    return Uint8List.sublistView(tiff, offset, offset + count);
  }
  return null;
}
