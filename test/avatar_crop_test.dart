import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/features/profile/avatar_crop_screen.dart';

Future<ui.Image> _solidImage(int width, int height) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    Paint()..color = const Color(0xFF3A7BD5),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(width, height);
  picture.dispose();
  return image;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('حساب المربع اللي بيتقص', () {
    test('صورة عريضة: المربع بياخد أصغر بُعد من غير تمديد', () {
      // صورة 1000×500 في مربع 300×300 → بتتعرض 600×300 (غلاف)
      final rect = squareSourceRect(
        imageSize: const Size(1000, 500),
        childSize: const Size(600, 300),
        viewportSize: const Size(300, 300),
        transform: Matrix4.identity(),
      );
      expect(rect, const Rect.fromLTWH(0, 0, 500, 500));
    });

    test('بعد السحب: المربع بيتحرك مع الصورة', () {
      final rect = squareSourceRect(
        imageSize: const Size(1000, 500),
        childSize: const Size(600, 300),
        viewportSize: const Size(300, 300),
        transform: Matrix4.identity()..translate(-150.0, 0.0),
      );
      expect(rect.left, closeTo(250, 0.01));
      expect(rect.width, closeTo(500, 0.01));
    });

    test('بعد التكبير: المربع بيصغر في إحداثيات الصورة', () {
      final rect = squareSourceRect(
        imageSize: const Size(1000, 500),
        childSize: const Size(600, 300),
        viewportSize: const Size(300, 300),
        transform: Matrix4.identity()..scale(2.0),
      );
      expect(rect.width, closeTo(250, 0.01));
    });

    test('مفيش خروج عن حدود الصورة', () {
      final rect = squareSourceRect(
        imageSize: const Size(1000, 500),
        childSize: const Size(600, 300),
        viewportSize: const Size(300, 300),
        transform: Matrix4.identity()..translate(60.0, 60.0),
      );
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(1000));
      expect(rect.bottom, lessThanOrEqualTo(500));
      expect(rect.width, rect.height);
    });
  });

  test('القص بيرجّع مربع 512×512', () async {
    final image = await _solidImage(900, 600);
    final png = await renderSquareCrop(
      image,
      const Rect.fromLTWH(100, 50, 400, 400),
    );
    image.dispose();

    expect(png, isA<Uint8List>());
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    expect(frame.image.width, 512);
    expect(frame.image.height, 512);
    frame.image.dispose();
  });
}
