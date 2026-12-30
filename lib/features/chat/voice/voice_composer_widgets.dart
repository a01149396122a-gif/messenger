import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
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
class VoiceRecordHost extends StatefulWidget {
  const VoiceRecordHost({
    super.key,
    required this.controller,
    this.recordingEnabled = true,
    required this.child,
  });

  final VoiceRecordController controller;
  /// Text is present: the stable action is send, not a recording target.
  final bool recordingEnabled;
  final Widget child;

  @override
  State<VoiceRecordHost> createState() => _VoiceRecordHostState();
}

class _VoiceRecordHostState extends State<VoiceRecordHost> {
  /// مفتاح زرار المايك: بيتحدد بيه إذا كان النزول جوه مساحته.
  final GlobalKey _micKey = GlobalKey();

  /// الإيماءة بدأت من المايك (مش من أي حتة تانية في الشريط).
  bool _armed = false;

  /// توكن إيقاف تمرير الأب أثناء إيماءة التسجيل.
  ///
  /// السحب لأعلى على المايك بيقفل التسجيل، ولو الأب `ListView` بيسكرول مع
  /// نفس الحركة (VOICE-002: ٩٨px). `position.hold` هو الطريق الرسمي لمنع
  /// تمرير الأب في وسط إيماءة مخصّصة، ومن غير ما نتنافس في الـgesture arena.
  Object? _scrollHoldToken;

  /// تساهل بسيط حوالين الزرار: صباع بيعدي بـ٨dp بره الدايرة لسه بيقصد الزرار.
  static const double _hitSlop = 8;

  void _holdParentScroll() {
    if (_scrollHoldToken != null) return;
    final ScrollableState? scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    final Object token = Object();
    scrollable.position.hold(token);
    _scrollHoldToken = token;
  }

  void _releaseParentScroll() {
    final Object? token = _scrollHoldToken;
    if (token == null) return;
    _scrollHoldToken = null;
    Scrollable.maybeOf(context)?.position.release(token);
  }

  @override
  void dispose() {
    _releaseParentScroll();
    super.dispose();
  }

  bool _insideMic(Offset global) {
    final RenderObject? object = _micKey.currentContext?.findRenderObject();
    if (object is! RenderBox || !object.hasSize) return false;
    final Offset local = object.globalToLocal(global);
    return (Offset.zero & object.size).inflate(_hitSlop).contains(local);
  }

  @override
  Widget build(BuildContext context) {
    final TextDirection direction = Directionality.of(context);
    return _VoiceMicScope(
      micKey: _micKey,
      child: AnimatedBuilder(
        animation: widget.controller,
        // الشريط نفسه ما بيتبنيش من جديد: الغلاف بس هو اللي بيتغيّر لما
        // الحالة تتغيّر (ماسك السحب الرأسي بيظهر وقت التسجيل بس).
        builder: (BuildContext context, Widget? child) {
          final bool recording =
              widget.controller.state != VoiceRecordState.idle;
          return RawGestureDetector(
            // ماسك السحب الرأسي لازم يشارك في الـgesture arena **من لحظة
            // النزول**، مش لما التسجيل يبدأ: الإيماءة بتبدأ على المايك قبل ما
            // الحالة تبقى holding، وأي ماسك بيتضاف بعد كده ما بيلحقش الـarena
            // فيبقى الـListView بيسكرول مع السحب (VOICE-002: ٩٨px).
            // المسجّل ده بيتنافس بس لما الإيماءة مسلّحة (`_armed`)، فالسحب
            // العادي على الكومبوزر بيفضل بيسكرول الليست زي ما هو.
            // مكانه **بره** الـListener: التوصيل بيبدأ من الأعمق، فالـListener
            // بتاعنا بيظبط `_armed` قبل ما المسجّل ده يشوف الحدث ويقرر ينافس.
            behavior: HitTestBehavior.translucent,
            gestures: <Type, GestureRecognizerFactory>{
              _ArmedVerticalDrag:
                  GestureRecognizerFactoryWithHandlers<_ArmedVerticalDrag>(
                () => _ArmedVerticalDrag(isArmed: () => _armed),
                (_ArmedVerticalDrag instance) {},
              ),
            },
            child: Listener(
            // الشفافية: بنشوف النزول اللي بيحصل على المايك (واللي بيحصل
            // في الشريط وقت التسجيل)، من غير ما ناكل أي حدث.
            behavior: HitTestBehavior.translucent,
            onPointerDown: (PointerDownEvent event) {
              // **المايك بس هو اللي بيبدأ التسجيل.** قبل كده أي نزول في
              // الكومبوزر — بما فيهم خانة الكتابة — كان بيبدأ الإيماءة،
              // وبعد ١٣٠ms التسجيل بيبدأ والشريط بيتحوّل لشريط تسجيل،
              // فالمستخدم اللي كان عايز يكتب كان بيلاقي نفسه بيسجّل.
              if (!recording &&
                  (!widget.recordingEnabled || !_insideMic(event.position))) {
                return;
              }
              _armed = true;
              _holdParentScroll();
              widget.controller.onPointerDown(event.position);
            },
            onPointerMove: (PointerMoveEvent event) {
              if (!_armed) return;
              widget.controller.onPointerMove(event.position,
                  direction: direction);
            },
            onPointerUp: (_) {
              if (!_armed) return;
              _armed = false;
              _releaseParentScroll();
              widget.controller.onPointerUp();
            },
            onPointerCancel: (_) {
              if (!_armed) return;
              _armed = false;
              _releaseParentScroll();
              widget.controller.onPointerCancel();
            },
            child: child,
            ),
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// مسجّل سحب رأسي بينافس على الإيماءة **بس** لو النزول كان على المايك.
///
/// من غيره ماسك الليست بيكسب الـarena، فالسحب لأعلى على المايك بيلغي أو يقفل
/// التسجيل **وبيسكرول القايمة معاه** — نفس الإيماءة بتعمل حاجتين.
class _ArmedVerticalDrag extends VerticalDragGestureRecognizer {
  _ArmedVerticalDrag({required this.isArmed});

  final bool Function() isArmed;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (!isArmed()) return;
    super.addAllowedPointer(event);
  }

  @override
  void handleEvent(PointerEvent event) {
    // أول حركة على المايك بتحسم الـarena لصالحنا: الحركة دي للتسجيل، مش
    // تمرير للقايمة.
    if (event is PointerMoveEvent) resolve(GestureDisposition.accepted);
    super.handleEvent(event);
  }
}

/// بيوصّل مفتاح زرار المايك من [VoiceRecordHost] لأي ويدجت جوّه الشريط.
class _VoiceMicScope extends InheritedWidget {
  const _VoiceMicScope({required this.micKey, required super.child});

  final GlobalKey micKey;

  static GlobalKey? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_VoiceMicScope>()?.micKey;

  @override
  bool updateShouldNotify(_VoiceMicScope oldWidget) =>
      micKey != oldWidget.micKey;
}

/// بيعلّم زرار المايك كبداية إيماءة التسجيل.
///
/// [VoiceRecordHost] بيقرا مساحة الويدجت ده ويقبل النزول اللي جواه بس —
/// فخانة الكتابة وباقي الشريط مش بيعملوا تسجيل. لو مفيش [VoiceRecordHost]
/// فوقه (شاشات بتعرض الشريط من غير ماكينة صوت)، بيرجّع الابن زي ما هو.
class VoiceMicAnchor extends StatelessWidget {
  const VoiceMicAnchor({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final GlobalKey? key = _VoiceMicScope.of(context);
    if (key == null) return child;
    return KeyedSubtree(key: key, child: child);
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
