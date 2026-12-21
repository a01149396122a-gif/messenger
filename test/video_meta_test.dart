import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/video_meta.dart';

/// صندوق MP4: الطول (4) + النوع (4) + المحتوى.
Uint8List box(String type, List<int> payload) {
  final out = BytesBuilder();
  final size = payload.length + 8;
  out.add(<int>[(size >> 24) & 0xFF, (size >> 16) & 0xFF, (size >> 8) & 0xFF, size & 0xFF]);
  out.add(type.codeUnits);
  out.add(payload);
  return out.toBytes();
}

Uint8List mvhdV0({required int timescale, required int duration}) {
  final payload = ByteData(100);
  payload.setUint8(0, 0); // version
  payload.setUint32(12, timescale);
  payload.setUint32(16, duration);
  return box('mvhd', payload.buffer.asUint8List());
}

Uint8List mvhdV1({required int timescale, required int duration}) {
  final payload = ByteData(112);
  payload.setUint8(0, 1); // version
  payload.setUint32(20, timescale);
  payload.setUint64(24, duration);
  return box('mvhd', payload.buffer.asUint8List());
}

Uint8List tkhdBox({required int width, required int height}) {
  final payload = ByteData(92);
  payload.setUint8(0, 0);
  payload.setUint32(76, width << 16);
  payload.setUint32(80, height << 16);
  return box('tkhd', payload.buffer.asUint8List());
}

Uint8List stsdBox({required int width, required int height}) {
  final entry = ByteData(86);
  // عرض/ارتفاع VisualSampleEntry عند +16 من بداية محتوى المدخل
  // (= +24 من بداية الصندوق).
  entry.setUint16(16, width);
  entry.setUint16(18, height);
  final entryBytes = <int>[
    ...<int>[(94 >> 24) & 0xFF, (94 >> 16) & 0xFF, (94 >> 8) & 0xFF, 94],
    ...'avc1'.codeUnits,
    ...entry.buffer.asUint8List(),
  ];
  final payload = ByteData(8);
  payload.setUint32(4, 1); // عدد المدخلات
  return box('stsd', <int>[...payload.buffer.asUint8List(), ...entryBytes]);
}

void main() {
  test('بيقرا المدة من mvhd نسخة 0', () {
    final file = box('moov', mvhdV0(timescale: 1000, duration: 3000));
    expect(mp4DurationMs(file), 3000);
  });

  test('بيقرا المدة من mvhd نسخة 1 (64-bit)', () {
    final file = box('moov', mvhdV1(timescale: 90000, duration: 270000));
    expect(mp4DurationMs(file), 3000);
  });

  test('بيتخطى صناديق تانية قبل moov', () {
    final bytes = BytesBuilder()
      ..add(box('ftyp', <int>[0x69, 0x73, 0x6F, 0x6D]))
      ..add(box('free', List<int>.filled(16, 0)))
      ..add(box('moov', mvhdV0(timescale: 600, duration: 1200)));
    expect(mp4DurationMs(bytes.toBytes()), 2000);
  });

  test('بيقرا العرض والارتفاع من tkhd', () {
    final trak = box('trak', tkhdBox(width: 320, height: 240));
    final file = box('moov', <int>[
      ...mvhdV0(timescale: 1000, duration: 3000),
      ...trak,
    ]);
    final meta = readVideoMeta(file);
    expect(meta.durationMs, 3000);
    expect(meta.width, 320);
    expect(meta.height, 240);
  });

  test('stsd أدق من tkhd لما الاتنين موجودين', () {
    final stbl = box('stbl', stsdBox(width: 480, height: 270));
    final minf = box('minf', stbl);
    final mdia = box('mdia', minf);
    final trak = box('trak', <int>[
      ...tkhdBox(width: 320, height: 240),
      ...mdia,
    ]);
    final file = box('moov', <int>[
      ...mvhdV0(timescale: 1000, duration: 1000),
      ...trak,
    ]);
    final meta = readVideoMeta(file);
    expect(meta.width, 480);
    expect(meta.height, 270);
  });

  test('مدة صفر أو timescale صفر بترجع null', () {
    expect(mp4DurationMs(box('moov', mvhdV0(timescale: 1000, duration: 0))), isNull);
    expect(mp4DurationMs(box('moov', mvhdV0(timescale: 0, duration: 1000))), isNull);
  });

  test('ملف مش MP4 (webm) بيرجع null من غير ما يرمي', () {
    final webm = Uint8List.fromList(<int>[0x1A, 0x45, 0xDF, 0xA3, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(mp4DurationMs(webm), isNull);
  });

  test('بايتات قصيرة أو تالفة بترجع null', () {
    expect(mp4DurationMs(Uint8List.fromList(<int>[0, 0, 0])), isNull);
    expect(mp4DurationMs(Uint8List.fromList(List<int>.filled(32, 0xFF))), isNull);
  });
}
