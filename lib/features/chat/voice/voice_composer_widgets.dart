import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../../../core/design_tokens/voice_tokens.dart';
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
      // الشريط بيسحب لأعلى للقفل، وده سحب رأسي: من غير ما نمسك الـgesture
      // arena، أي ليست حوالين الشريط بيتسكرول في نفس الحركة (اتقاس: ٩٨px
      // والعداد بيسجل). الـ`Listener` بياخد المؤشر خام ومش بيمنع حد،
      // فاللي بيمنع السكرول هو ده.
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onVerticalDragStart: (_) {},
        onVerticalDragUpdate: (_) {},
        onVerticalDragEnd: (_) {},
        child: child,
      ),
    );
  }
}

/// الموجة الحية: أعمدة بتترسم من عيّنات [WaveformEngine] من غير أي
/// `setState` على الشات — الرسم بيتعاد عن طريق `repaint` على الـnotifier.
///
/// الألوان **مطلوبة** مش ليها افتراضي: الموجة بتاخد ألوانها من باليتة
/// الشات زي أي عنصر تاني في الشاشة. الافتراضي القديم كان سيان من
/// `VoiceTokens`، فأي مكان بينسى يمرّر لون كان بيرجّع الأزرق.
class LiveEcgWaveform extends StatelessWidget {
  const LiveEcgWaveform({
    super.key,
    required this.samples,
    required this.color,
    required this.mutedColor,
  });

  final ValueListenable<List<double>> samples;

  /// أعمدة الصوت المسموع.
  final Color color;

  /// الجزء الساكت: أعمدة قصيرة باهتة، مش خط ممتد.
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

/// رسام الموجة (ECG): أعمدة بتطول مع الصوت.
///
/// كل الأرقام من [VoiceTokens]. العرض بيتقسّم على عدد الأعمدة اللي تدخل
/// فيه بالتساوي، فالمساحة كلها مشغولة من أول بكسل لآخر بكسل — الشريط
/// العريض بيعرض أعمدة أكتر، والضيق أعمدة أقل، ومفيش فراغ على أي ناحية.
class LiveWaveformPainter extends CustomPainter {
  LiveWaveformPainter({
    required this.samples,
    required this.color,
    required this.mutedColor,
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
    final int count = math.min(fits, values.length);
    final int offset = values.length - count;
    final double step = size.width / count;
    final double maxHeight = math.min(VoiceTokens.maxBarHeightPx, size.height);
    final double baselineY = size.height / 2;
    final Paint paint = Paint()..style = PaintingStyle.fill;

    for (int i = 0; i < count; i++) {
      final double sample = values[offset + i].clamp(0.0, 1.0);
      final double height =
          VoiceTokens.minBarHeightPx +
          sample * (maxHeight - VoiceTokens.minBarHeightPx);
      final double x = i * step + (step - VoiceTokens.barWidthPx) / 2;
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
