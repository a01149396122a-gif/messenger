import 'package:flutter/material.dart';

import '../../theme/design_tokens.dart';

/// نقش خلفية المحادثة على طريقة واتساب: رسومات خطية كبيرة (15–25dp)
/// متوزّعة على شبكة مش متراصة، بزوايا مختلفة، وبينها لمسات صغيرة (نقط
/// ونجوم) بتملا الفراغات.
///
/// الرسم بالخط (MaterialIcons) مش صور: مفيش أصل صورة في الحزمة.
class ChatDoodlePainter extends CustomPainter {
  const ChatDoodlePainter({required this.color});

  final Color color;

  /// رسومات كبيرة مقروءة على الزووم العادي.
  static const List<IconData> _motifs = <IconData>[
    Icons.photo_camera_outlined,
    Icons.mail_outline_rounded,
    Icons.public_rounded,
    Icons.local_cafe_outlined,
    Icons.edit_outlined,
    Icons.headphones_outlined,
    Icons.card_giftcard_outlined,
    Icons.music_note_outlined,
    Icons.eco_outlined,
    Icons.shopping_bag_outlined,
    Icons.cake_outlined,
    Icons.brush_outlined,
    Icons.local_florist_outlined,
    Icons.umbrella_outlined,
    Icons.bolt_outlined,
    Icons.sports_basketball_outlined,
    Icons.icecream_outlined,
    Icons.attach_file_rounded,
    Icons.north_east_rounded,
    Icons.star_border_rounded,
    Icons.phone_outlined,
    Icons.videocam_outlined,
    Icons.alarm_outlined,
    Icons.calculate_outlined,
  ];

  static double _rand(int seed) {
    final int x = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (x % 10000) / 10000;
  }

  void _glyph(Canvas canvas, IconData icon, double x, double y, double size,
      double angle) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily, // design-lint: ok (خط الأيقونة جاي من IconData نفسه، مش خط مثبت)
          package: icon.fontPackage,
          fontSize: size,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final double cell = Sizes.doodleCell;
    final int cols = (size.width / cell).ceil() + 2;
    final int rows = (size.height / cell).ceil() + 2;

    // 1) الرسومات الكبيرة.
    for (int r = 0; r < rows; r++) {
      final double rowShift = (r.isEven ? 0 : cell / 2);
      for (int c = 0; c < cols; c++) {
        final int seed = r * 1013 + c * 7919;
        final int pick =
            (_rand(seed) * _motifs.length).floor() % _motifs.length;
        final double x =
            c * cell + rowShift + (_rand(seed + 5) - 0.5) * cell * 0.7;
        final double y = r * cell + (_rand(seed + 7) - 0.5) * cell * 0.7;
        final double glyph =
            Sizes.doodleGlyphMin + _rand(seed + 11) * Sizes.doodleGlyphRange;
        final double angle = (_rand(seed + 17) - 0.5) * 1.6;
        _glyph(canvas, _motifs[pick], x, y, glyph, angle);
      }
    }

    // 2) اللمسات الصغيرة: نقط ونجوم في الفراغات.
    final double accent = Sizes.doodleAccentCell;
    final int aCols = (size.width / accent).ceil() + 2;
    final int aRows = (size.height / accent).ceil() + 2;
    final Paint dot = Paint()..color = color;
    for (int r = 0; r < aRows; r++) {
      final double rowShift = (r.isEven ? 0 : accent / 2);
      for (int c = 0; c < aCols; c++) {
        final int seed = r * 733 + c * 433;
        final double roll = _rand(seed);
        if (roll > 0.55) continue;
        final double x =
            c * accent + rowShift + (_rand(seed + 3) - 0.5) * accent * 0.8;
        final double y = r * accent + (_rand(seed + 9) - 0.5) * accent * 0.8;
        if (roll < 0.35) {
          canvas.drawCircle(Offset(x, y), Sizes.doodleDotRadius, dot);
        } else {
          _glyph(canvas, Icons.star_rounded, x, y,
              Sizes.doodleAccentGlyph + _rand(seed + 13) * 3, _rand(seed + 19));
        }
      }
    }
  }

  @override
  bool shouldRepaint(ChatDoodlePainter oldDelegate) =>
      oldDelegate.color != color;
}
