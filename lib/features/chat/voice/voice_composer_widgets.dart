import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../core/design_tokens/voice_tokens.dart';
import '../../../theme/tokens.dart' show Opacities;
import 'voice_record_controller.dart';

/// المضيف الثابت لأحداث اللمس في الكومبوزر.
///
/// ## القاعدة اللي الملف ده موجود عشانها
///
/// الإيماءة بتموت لو الويدجت اللي استقبل `PointerDown` اتشال من الشجرة أو
/// اتغيّر نوعه/مفتاحه قبل `PointerUp`. في التطبيق ده الكومبوزر بيتحول من
/// شريط كتابة لشريط تسجيل لحظة بدء التسجيل، وده كان بيقتل الإيماءة في
/// نصّها. الحل: [Listener] واحد **ثابت** فوق الاتنين — نوعه ومفتاحه ما
/// بيتغيّرش أبداً — وكل اللي تحته بيتغيّر براحته. مسار المؤشر بيتسجّل عند
/// النزول على المستمع ده، فبيفضل يستقبل التحريك والرفع حتى بعد ما الطفل
/// اللي تحت الصباع يتم استبداله.
///
/// وكل الإحداثيات بتتمرر **عامة** (global) زي ما الحدث جايبها، فالماكينة
/// ما بتحتاجش تعرف موضع أي ويدجت.
class VoiceRecordHost extends StatelessWidget {
  const VoiceRecordHost({
    super.key,
    required this.controller,
    required this.child,
  });

  final VoiceRecordController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final TextDirection direction = Directionality.of(context);
    return Listener(
      // الشفافية عشان النزول على أي جزء من الشريط (مش على الزر بس) يبدأ
      // الإيماءة، زي زر واتساب اللي بيسحب من أي مكان على الشريط.
      behavior: HitTestBehavior.translucent,
      onPointerDown: (PointerDownEvent event) =>
          controller.onPointerDown(event.position),
      onPointerMove: (PointerMoveEvent event) =>
          controller.onPointerMove(event.position, direction: direction),
      onPointerUp: (_) => controller.onPointerUp(),
      onPointerCancel: (_) => controller.onPointerCancel(),
      child: child,
    );
  }
}

/// الموجة الحية: أعمدة بتترسم من عيّنات [WaveformEngine] من غير أي
/// `setState` على الشات — الرسم بيتعاد عن طريق `repaint` على الـnotifier.
class LiveEcgWaveform extends StatelessWidget {
  const LiveEcgWaveform({
    super.key,
    required this.samples,
    this.color = VoiceTokens.accentCyan,
    this.mutedColor = VoiceTokens.mutedWave,
  });

  final ValueListenable<List<double>> samples;
  final Color color;
  final Color mutedColor;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: LiveWaveformPainter(
          samples: samples,
          color: color,
          mutedColor: mutedColor,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// رسام الموجة (ECG): خط أساس باهت + أعمدة بتطول مع الصوت.
///
/// كل الأرقام من [VoiceTokens]، والرسم بيستخدم آخر العيّنات اللي تدخل في
/// العرض المتاح — فالشريط الضيق بيرسم أعمدة أقل مش أعمدة مضغوطة.
class LiveWaveformPainter extends CustomPainter {
  LiveWaveformPainter({
    required this.samples,
    this.color = VoiceTokens.accentCyan,
    this.mutedColor = VoiceTokens.mutedWave,
  }) : super(repaint: samples);

  final ValueListenable<List<double>> samples;
  final Color color;
  final Color mutedColor;

  @override
  void paint(Canvas canvas, Size size) {
    final List<double> values = samples.value;
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;

    const double stride = VoiceTokens.barWidthPx + VoiceTokens.barGapPx;
    final int fits = (size.width / stride).floor();
    if (fits <= 0) return;

    // آخر العيّنات بس: الموجة بتتحرك من اليمين للشمال زي شريط التسجيل.
    final int count = fits < values.length ? fits : values.length;
    final int offset = values.length - count;
    final Paint paint = Paint()..style = PaintingStyle.fill;

    // خط الأساس: بيبان لما الصوت يسكت، عشان الشريط ما يبقاش فاضي.
    final double baselineY = size.height / 2;
    paint.color = mutedColor.withValues(alpha: Opacities.a35);
    canvas.drawRect(
      Rect.fromLTWH(0, baselineY - VoiceTokens.minBarHeightPx / 2, size.width,
          VoiceTokens.minBarHeightPx),
      paint,
    );

    for (int i = 0; i < count; i++) {
      final double sample = values[offset + i].clamp(0.0, 1.0);
      final double height = VoiceTokens.minBarHeightPx +
          sample * (VoiceTokens.maxBarHeightPx - VoiceTokens.minBarHeightPx);
      final double x = i * stride;
      final Rect bar = Rect.fromLTWH(
        x,
        baselineY - height / 2,
        VoiceTokens.barWidthPx,
        height,
      );
      paint.color = sample > 0 ? color : mutedColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          bar,
          const Radius.circular(VoiceTokens.barCornerRadius),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant LiveWaveformPainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.color != color ||
      oldDelegate.mutedColor != mutedColor;
}
