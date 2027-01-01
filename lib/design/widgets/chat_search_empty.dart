import 'package:flutter/material.dart';

import '../../theme/app_palette.dart';
import '../../theme/design_tokens.dart';

/// الحالة الفاضية للبحث في قايمة الدردشات — من قسم (ك-٣) في مرجع التصميم:
/// رسمة فقاعة محادثة بلون أخضر فاتح جواها خطين، وعدسة مكبّرة بإطار أخضر،
/// وتحت منها النص بس.
///
/// الرسمة حوالي 125px عرض، وبينها وبين النص ~40px. النص 16/400 بلون النص
/// الأساسي، سطرين في النص، مفيش زرار تحت.
class ChatSearchEmpty extends StatelessWidget {
  const ChatSearchEmpty({super.key, this.onClear});

  /// «امسح البحث» — طريق خروج من البحث الفاضي.
  final VoidCallback? onClear;

  /// عرض الرسمة زي ما اتقاس في المرجع.
  static const double artWidth = 125;
  static const double artHeight = 96;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.p;
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            SizedBox(
              width: artWidth,
              height: artHeight,
              child: CustomPaint(
                key: const Key('chat-search-empty-art'),
                painter: _SearchArtPainter(
                  bubble: palette.accent,
                  ink: palette.bg,
                  rim: palette.accent,
                ),
              ),
            ),
            const SizedBox(height: Space.u40),
            Text(
              'لم يتم العثور على أي دردشات أو جهات اتصال أو رسائل',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                height: 22 / 16,
                fontWeight: FontWeight.w400,
                color: palette.textPrimary,
              ),
            ),
            if (onClear != null) ...<Widget>[
              const SizedBox(height: Space.u16),
              TextButton(
                onPressed: onClear,
                child: const Text('امسح البحث'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// فقاعة + عدسة مكبّرة. الألوان بتتاخد من الباليت عشان الثيمات كلها تشتغل.
class _SearchArtPainter extends CustomPainter {
  const _SearchArtPainter({
    required this.bubble,
    required this.ink,
    required this.rim,
  });

  final Color bubble;
  final Color ink;
  final Color rim;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;

    // الفقاعة: مستطيل باستدارة، مايلة شوية زي الرسمة.
    final RRect bubbleRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 4, w * 0.72, h * 0.56),
      const Radius.circular(Radii.r12),
    );
    canvas.drawRRect(
      bubbleRect,
      Paint()..color = bubble.withValues(alpha: Opacities.a35),
    );
    canvas.drawRRect(
      bubbleRect,
      Paint()
        ..color = bubble
        ..style = PaintingStyle.stroke
        ..strokeWidth = Sizes.borderWidth * 2,
    );

    // الخطين جوه الفقاعة.
    final Paint line = Paint()
      ..color = bubble
      ..strokeWidth = Sizes.borderWidth * 2
      ..strokeCap = StrokeCap.round;
    final double lineStart = w * 0.12;
    final double lineEnd = w * 0.60;
    canvas.drawLine(
      Offset(lineStart, h * 0.26),
      Offset(lineEnd, h * 0.26),
      line,
    );
    canvas.drawLine(
      Offset(lineStart, h * 0.42),
      Offset(lineEnd * 0.82, h * 0.42),
      line,
    );

    // العدسة: دايرة بإطار أخضر ومقبض، على ركن الفقاعة الشمال تحت.
    final Offset lens = Offset(w * 0.72, h * 0.68);
    final double radius = w * 0.17;
    canvas.drawCircle(
      lens,
      radius,
      Paint()..color = ink.withValues(alpha: Opacities.a60),
    );
    canvas.drawCircle(
      lens,
      radius,
      Paint()
        ..color = rim
        ..style = PaintingStyle.stroke
        ..strokeWidth = Sizes.borderWidth * 3,
    );
    canvas.drawLine(
      lens + Offset(radius * 0.72, radius * 0.72),
      lens + Offset(radius * 1.5, radius * 1.5),
      Paint()
        ..color = rim
        ..strokeWidth = Sizes.borderWidth * 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_SearchArtPainter old) =>
      old.bubble != bubble || old.ink != ink || old.rim != rim;
}
