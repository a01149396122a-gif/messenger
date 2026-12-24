import 'dart:typed_data';

/// ميتاداتا الفيديو من بايتات الملف نفسه: المدة والعرض والارتفاع.
///
/// البايتات كفاية: مفيش مشغل ولا شبكة ولا `dart:io`. الفكرة إن حقول
/// `duration_ms` و`media_width` و`media_height` متعتمدش على إن المعاينة
/// اشتغلت: لو المشغل فشل أو المستخدم نشر بسرعة، القيم تكون معروفة وبتتخزن.
class VideoMeta {
  const VideoMeta({this.durationMs, this.width, this.height});

  final int? durationMs;
  final int? width;
  final int? height;

  bool get isEmpty => durationMs == null && width == null && height == null;
}

/// مدة الفيديو بالملي ثانية من صندوق `mvhd`، أو `null` لو الملف مش MP4/MOV
/// أو المدة مش مكتوبة (ملفات fragmented اللي `mvhd` بتاعها صفر).
int? mp4DurationMs(Uint8List bytes) => readVideoMeta(bytes).durationMs;

/// بيدور على الميتاداتا في MP4/MOV. بيرجع [VideoMeta] فاضية لو الملف مش
/// MP4/MOV (webm/mkv مثلًا) أو البايتات مش مكتملة.
VideoMeta readVideoMeta(Uint8List bytes) {
  if (bytes.length < 16) return const VideoMeta();
  final data = ByteData.sublistView(bytes);
  final moov = _findBox(data, 0, bytes.length, 'moov');
  if (moov == null) return const VideoMeta();

  final durationMs = _durationMs(data, moov);
  final trak = _findBox(data, moov.payloadStart, moov.end, 'trak');
  final dims = trak == null
      ? null
      : _dims(data, trak) ?? _trackHeaderDims(data, trak);
  return VideoMeta(
    durationMs: durationMs,
    width: dims?.width,
    height: dims?.height,
  );
}

int? _durationMs(ByteData data, _Box moov) {
  final mvhd = _findBox(data, moov.payloadStart, moov.end, 'mvhd');
  if (mvhd == null) return null;
  final start = mvhd.payloadStart;
  if (start + 20 > mvhd.end) return null;
  final version = data.getUint8(start);
  int timescale;
  int duration;
  if (version == 1) {
    if (start + 32 > mvhd.end) return null;
    timescale = data.getUint32(start + 20);
    // `getUint64` بيرمي UnsupportedError على Dart Web (JS مفيش ٦٤-بت
    // صحيح): بنقرا النصين العلوي والسفلي كـ32-بت ونركّبهم. فيديو أطول من
    // ٤٩ يوم مش موجود عمليًا، فالسقف ده كفاية وبيتجاهل الجزء العلوي لو
    // أكبر من صفر بطريقة آمنة.
    final int hi = data.getUint32(start + 24);
    final int lo = data.getUint32(start + 28);
    duration = hi > 0 ? hi * 0x100000000 + lo : lo;
  } else {
    timescale = data.getUint32(start + 12);
    duration = data.getUint32(start + 16);
  }
  if (timescale <= 0 || duration <= 0) return null;
  final ms = (duration * 1000 / timescale).round();
  return ms > 0 ? ms : null;
}

/// المقاس المشفّر من `stsd` (أدق من مقاس العرض في `tkhd`).
_Dims? _dims(ByteData data, _Box trak) {
  final mdia = _findBox(data, trak.payloadStart, trak.end, 'mdia');
  if (mdia == null) return null;
  final minf = _findBox(data, mdia.payloadStart, mdia.end, 'minf');
  if (minf == null) return null;
  final stbl = _findBox(data, minf.payloadStart, minf.end, 'stbl');
  if (stbl == null) return null;
  final stsd = _findBox(data, stbl.payloadStart, stbl.end, 'stsd');
  if (stsd == null) return null;
  // stsd: version+flags (4) ثم عدد المدخلات (4) ثم أول مدخل.
  final entryStart = stsd.payloadStart + 8;
  if (entryStart + 8 > stsd.end) return null;
  final entrySize = data.getUint32(entryStart);
  if (entrySize < 32 || entryStart + entrySize > stsd.end) return null;
  final width = data.getUint16(entryStart + 24);
  final height = data.getUint16(entryStart + 26);
  if (width == 0 || height == 0) return null;
  return _Dims(width, height);
}

/// مقاس العرض من `tkhd` (16.16 fixed) — بديل لما `stsd` مش موجود.
_Dims? _trackHeaderDims(ByteData data, _Box trak) {
  final tkhd = _findBox(data, trak.payloadStart, trak.end, 'tkhd');
  if (tkhd == null) return null;
  final start = tkhd.payloadStart;
  if (start + 4 > tkhd.end) return null;
  final version = data.getUint8(start);
  final widthOffset = version == 1 ? 88 : 76;
  if (start + widthOffset + 8 > tkhd.end) return null;
  final width = data.getUint32(start + widthOffset) >> 16;
  final height = data.getUint32(start + widthOffset + 4) >> 16;
  if (width == 0 || height == 0) return null;
  return _Dims(width, height);
}

class _Dims {
  const _Dims(this.width, this.height);
  final int width;
  final int height;
}

class _Box {
  const _Box(this.payloadStart, this.end);
  final int payloadStart;
  final int end;
}

/// بيدوّر على صندوق بالاسم جوه نطاق، من غير ما ينزل جوه صناديق تانية.
_Box? _findBox(ByteData data, int start, int end, String type) {
  var pos = start;
  while (pos + 8 <= end) {
    var size = data.getUint32(pos);
    var header = 8;
    if (size == 1) {
      if (pos + 16 > end) return null;
      size = data.getUint64(pos + 8);
      header = 16;
    } else if (size == 0) {
      size = end - pos;
    }
    if (size < header || pos + size > end) return null;
    if (_typeAt(data, pos + 4) == type) {
      return _Box(pos + header, pos + size);
    }
    pos += size;
  }
  return null;
}

String _typeAt(ByteData data, int offset) {
  final codes = <int>[
    data.getUint8(offset),
    data.getUint8(offset + 1),
    data.getUint8(offset + 2),
    data.getUint8(offset + 3),
  ];
  return String.fromCharCodes(codes);
}
