import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;

import '../../data/media_cache.dart';
import '../../theme/tokens.dart';
import 'doodle_detail.dart';
import 'doodle_icons.g.dart';

/// نقش خلفية المحادثة على طريقة واتساب.
///
/// بيترسم **مرة واحدة** كبلاطة (tile) مربعة على `ui.Image`، وبعد كده
/// الخلفية بتتكرر بـ ImageShader — مش مئات الـpath في كل إطار.
///
/// البلاطة نفسها: رسومات 18–28dp على شبكة متزحزحة (staggered) 34–42dp
/// بهزّة ±6dp وزوايا ±45°، وبينها حشو صغير (نجوم 4 رؤوس، خطوط مموّجة،
/// نقط، قلوب) بعدد 1.5–2× الرسومات — ده اللي بيدي كثافة المرجع.
class DoodleTile {
  const DoodleTile._();

  /// مقاس البلاطة بالـdp. **360** من مواصفة المستخدم: التكرار لازم يبان
  /// منتظم على 360dp. (كان 560 — على 412 كان بيدّي دور أطول من اللازمة.)
  static const double size = 512;

  static final Map<String, Future<ui.Image>> _cache =
      <String, Future<ui.Image>>{};

  /// سقف البلاطات المحفوظة.
  ///
  /// كل بلاطة صورة على الـGPU (340×dpr مربع ≈ 1.8 ميجا على 2x)، والخريطة
  /// كانت بتكبر مع كل باليت وكل كثافة شاشة من غير أي سقف.
  static const int maxCachedTiles = 8;

  static bool _clearRegistered = false;

  static void _registerClearOnce() {
    if (_clearRegistered) return;
    _clearRegistered = true;
    MediaCache.registerMemoryCache(clear);
  }

  /// عدد الراسمين اللي شايلين كل صورة.
  ///
  /// الخريطة مش المالك الوحيد: `ChatDoodlePainter` بيحتفظ بالصورة ويستخدمها
  /// في كل إطار. `dispose()` لمجرد إن البلاطة خرجت من الخريطة (مسح كاش،
  /// تبديل حساب، أو تجاوز [maxCachedTiles]) كان بيسيب الراسم شايل صورة
  /// متحرّرة، وأول رسم بعدها بيرمي.
  static final Map<ui.Image, int> _refs = <ui.Image, int>{};

  /// صور خرجت من الخريطة وفيها راسم لسه شايلها: بتتحرّر لما آخر واحد
  /// يسيبها.
  static final Set<ui.Image> _pendingDispose = <ui.Image>{};

  /// الراسم بيقول إنه شايل الصورة.
  static void retain(ui.Image image) {
    _refs[image] = (_refs[image] ?? 0) + 1;
  }

  /// الراسم ساب الصورة: لو مفيش حد شايلها ومستنية تتحرّر، بتتحرّر دلوقتي.
  static void release(ui.Image image) {
    // صورة مش متسجّلة عندنا: مفيش حجز يتحرّر، ومينفعش نحرّرها من هنا —
    // الحجز غير المتوازن كان بيوصل لـdispose على صورة لسه بتترسم.
    if (!_refs.containsKey(image)) return;
    final int left = (_refs[image] ?? 1) - 1;
    if (left > 0) {
      _refs[image] = left;
      return;
    }
    _refs.remove(image);
    if (_pendingDispose.remove(image)) _disposeAfterFrame(image);
  }

  /// تحرير بعد نهاية الإطار: ممكن الصورة تكون في نص الرسم دلوقتي.
  static void _disposeAfterFrame(ui.Image image) {
    // في اختبار/سياق من غير ربط: مفيش إطار، فبنحرّر على طول.
    final WidgetsBinding binding;
    try {
      binding = WidgetsBinding.instance;
    } catch (_) {
      image.dispose();
      return;
    }
    if (binding.schedulerPhase == SchedulerPhase.idle) {
      image.dispose();
      return;
    }
    binding.addPostFrameCallback((_) => image.dispose());
    binding.scheduleFrame();
  }

  /// بيمسح البلاطات، وبيسيب تحرير الصور لحد ما آخر راسم يسيبها.
  static void clear() {
    final entries = _cache.values.toList(growable: false);
    _cache.clear();
    for (final future in entries) {
      future.then<void>(
        (image) {
          if ((_refs[image] ?? 0) > 0) {
            _pendingDispose.add(image);
          } else {
            _disposeAfterFrame(image);
          }
        },
        onError: (Object _) {},
      );
    }
  }

  static Future<ui.Image> image({
    required Color color,
    required double devicePixelRatio,
  }) {
    _registerClearOnce();
    final String key =
        '${color.toARGB32()}|${devicePixelRatio.toStringAsFixed(2)}';
    final existing = _cache[key];
    if (existing != null) return existing;
    while (_cache.length >= maxCachedTiles) {
      final oldest = _cache.remove(_cache.keys.first);
      // الصورة القديمة بتتحرّر بعد ما تكون جاهزة — وبعد ما آخر راسم
      // شايلها يسيبها.
      oldest?.then<void>((image) {
        if ((_refs[image] ?? 0) > 0) {
          _pendingDispose.add(image);
        } else {
          _disposeAfterFrame(image);
        }
      }, onError: (Object _) {});
    }
    final future = _render(color: color, dpr: devicePixelRatio);
    _cache[key] = future;
    // رسم فشل مايفضلش محبوس في الخريطة: مدخل فاشل = بلاطة ميتة للأبد.
    future.then<void>(
      (_) {},
      onError: (Object _) {
        if (identical(_cache[key], future)) _cache.remove(key);
      },
    );
    return future;
  }

  static Future<ui.Image> _render({
    required Color color,
    required double dpr,
  }) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.scale(dpr);
    _paintTile(canvas, color);
    final ui.Picture picture = recorder.endRecording();
    final ui.Image img = await picture.toImage(
      (size * dpr).round(),
      (size * dpr).round(),
    );
    picture.dispose();
    return img;
  }

  /// خلط إحصائي حقيقي: [_rand] بترجّع قيم متتابعة على خط قطري (كل خطوة
  /// ٠٫٥٢٤٥)، فبتفشل في أخذ عينات عشوائية مستقلة زي التكديس.
  static double _hash(int seed) {
    int x = seed & 0x7fffffff;
    x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff;
    x = x ^ (x >> 16);
    return (x % 100000) / 100000;
  }

  static double _rand(int seed) {
    final int x = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (x % 10000) / 10000;
  }

  /// رسم أيقونة Lucide كمسار stroke.
  ///
  /// الأيقونات مسارات حقيقية مش خط أيقونات، فسُمك الخط بيتحكم فيه رقم واحد
  /// ([strokeDp]) وبيقسم على معامل التكبير عشان الأيقونة الكبيرة والصغيرة
  /// يطلعوا بنفس السُمك البصري — ده اللي Material Icons مكانش بيسمح بيه.
  /// الأيقونات بعد إضافة طبقة التفاصيل الداخلية — بتتبني مرة واحدة.
  static final List<DoodleIcon> _enhancedIcons = <DoodleIcon>[
    for (final Path p in kDoodleIconPaths) const DoodleDetailBuilder().build(p),
  ];

  static void _glyph(
    Canvas canvas,
    DoodleIcon icon,
    double x,
    double y,
    double sizeDp,
    double angle,
    Color color,
    double strokeDp,
  ) {
    final double scale = sizeDp / kDoodleIconViewBox;
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(angle);
    canvas.scale(scale);
    canvas.translate(-kDoodleIconViewBox / 2, -kDoodleIconViewBox / 2);
    final Paint p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeDp / scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(icon.base, p);
    // التفاصيل بتختفي تحت ١٦dp: في الأحجام الصغيرة بتتلخبط وتبقى بقعة.
    if (sizeDp >= 16) {
      final Paint d = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = (strokeDp * 0.68) / scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;
      canvas.drawPath(icon.detail, d);
    }
    canvas.restore();
  }

  /// نجمة رباعية صغيرة (حشو).
  static void _star4(Canvas canvas, Offset c, double r, Paint p) {
    final Path path = Path();
    for (int i = 0; i < 4; i++) {
      final double a = i * (3.14159265 / 2);
      path.moveTo(c.dx, c.dy);
      path.lineTo(c.dx + r * _cos(a), c.dy + r * _sin(a));
    }
    canvas.drawPath(path, p);
  }

  static double _cos(double a) => _sin(a + 1.5707963);
  static double _sin(double a) {
    // تقريب سريع كفاية لزوايا صغيرة في الرسم.
    double x = a;
    while (x > 3.14159265) {
      x -= 6.2831853;
    }
    while (x < -3.14159265) {
      x += 6.2831853;
    }
    return x - (x * x * x) / 6 + (x * x * x * x * x) / 120;
  }

  static void _heart(Canvas canvas, Offset c, double r, Paint p) {
    final Path path = Path()
      ..moveTo(c.dx, c.dy + r * 0.7)
      ..cubicTo(c.dx - r * 1.4, c.dy - r * 0.2, c.dx - r * 0.5,
          c.dy - r * 1.1, c.dx, c.dy - r * 0.35)
      ..cubicTo(c.dx + r * 0.5, c.dy - r * 1.1, c.dx + r * 1.4,
          c.dy - r * 0.2, c.dx, c.dy + r * 0.7)
      ..close();
    canvas.drawPath(path, p);
  }

  static void _squiggle(Canvas canvas, Offset c, double r, Paint p) {
    final Path path = Path()
      ..moveTo(c.dx - r, c.dy)
      ..cubicTo(c.dx - r * 0.5, c.dy - r, c.dx + r * 0.5, c.dy + r,
          c.dx + r, c.dy);
    canvas.drawPath(path, p);
  }

  static void _paintTile(Canvas canvas, Color color) {
    const double t = size;
    final Paint stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint solid = Paint()..color = color;

    final List<DoodleIcon> motifs = _enhancedIcons;

    // تكديس عضوي متعدد الأحجام بدل الشبكة المنتظمة (زي واتساب): طبقات
    // كبيرة ثم متوسطة ثم صغيرة تملأ الجيوب، بمسافة أمان بين كل أيقونة
    // واللي جنبها. الإسقاط دوري على الحواف فمفيش أيقونة بتتقطع.
    const List<List<double>> tiers = <List<double>>[
      <double>[34, 44],
      <double>[22, 30],
      <double>[12, 18],
      <double>[6, 10],
    ];
    const List<int> attempts = <int>[1600, 4500, 14000, 34000];

    /// فهرسة مكانية بدل مسح كل الموضوع.
    ///
    /// قبل كده كل محاولة كانت بتلف على **كل** اللي اتحط قبلها (54,100
    /// محاولة × مئات الموضوعات = ملايين المقارنات على الـUI isolate)،
    /// فأول إطار بعد تغيير الثيم كان بيهنّج الشات. الخلية 48dp أكبر من
    /// أوسع أيقونة (44dp)، فالجيران 3×3 بيكفوا وبيغطوا أقصى مسافة تصادم
    /// ممكنة — نفس النتيجة بالظبط، بس بمقارنات قليلة.
    const double cell = 48;
    final int cells = (t / cell).ceil();
    final Map<int, List<List<double>>> grid = <int, List<List<double>>>{};

    int cellIndex(double v) {
      final int i = (v / cell).floor() % cells;
      return i < 0 ? i + cells : i;
    }

    /// مسافة دورية (toroidal) إقليدية: أقرب صورة للأيقونة على البلاطة
    /// المتكررة، فمفيش تراكم عند الحواف ولا أيقونات بتلتصق عبر الحد.
    double toro(double a, double b) {
      final double d = (a - b).abs() % t;
      return d > t / 2 ? t - d : d;
    }

    /// تصادم مع الجيران بس: الخلايا الـ3×3 حوالين النقطة، مع اللف الدوري
    /// على الحواف.
    bool collides(double x, double y, double r) {
      final int cx = cellIndex(x);
      final int cy = cellIndex(y);
      for (int ox = -1; ox <= 1; ox++) {
        for (int oy = -1; oy <= 1; oy++) {
          final int nx = (cx + ox + cells) % cells;
          final int ny = (cy + oy + cells) % cells;
          final List<List<double>>? bucket = grid[ny * cells + nx];
          if (bucket == null) continue;
          for (final List<double> q in bucket) {
            final double dx = toro(x, q[0]);
            final double dy = toro(y, q[1]);
            final double need = r + q[2];
            if (dx * dx + dy * dy < need * need) return true;
          }
        }
      }
      return false;
    }

    for (int ti = 0; ti < tiers.length; ti++) {
      final double lo = tiers[ti][0];
      final double hi = tiers[ti][1];
      for (int k = 0; k < attempts[ti]; k++) {
        final int seed = ti * 99991 + k * 7919;
        final double r = (lo + _hash(seed) * (hi - lo)) / 2;
        final double x = _hash(seed + 101) * t;
        final double y = _hash(seed + 7919) * t;
        if (collides(x, y, r)) continue;
        (grid[cellIndex(y) * cells + cellIndex(x)] ??= <List<double>>[])
            .add(<double>[x, y, r]);
        final double sizeDp = r * 2;
        final double angle = (_hash(seed + 31) - 0.5) * 1.32; // ±38°
        final DoodleIcon icon =
            motifs[(_hash(seed + 47) * motifs.length).floor() % motifs.length];
        for (final Offset shift in <Offset>[
          Offset.zero,
          const Offset(-t, 0),
          const Offset(t, 0),
          const Offset(0, -t),
          const Offset(0, t),
        ]) {
          final Offset p = Offset(x, y) + shift;
          if (p.dx < -30 || p.dx > t + 30 || p.dy < -30 || p.dy > t + 30) {
            continue;
          }
          _glyph(canvas, icon, p.dx, p.dy, sizeDp, angle, color,
              Sizes.doodleStroke);
        }
      }
    }
  }
}

/// بترسم البلاطة المتكررة. لو الصورة لسه بتترسم، مفيش رسم (الخلفية اللون بس).
class ChatDoodlePainter extends CustomPainter {
  ChatDoodlePainter({required this.image, required this.dpr});

  final ui.Image? image;
  final double dpr;

  /// الشيدر بيتبني مرة واحدة لكل (صورة، dpr) بدل كل إطار.
  ///
  /// `ImageShader` مش رخيص، وقبل كده كان بيتبني في كل `paint()` — يعني
  /// مع كل سكرول في المحادثة. البلاطة نفسها متخزّنة أصلًا في `_cache`،
  /// فالفاضل كان الشيدر بس.
  Paint? _cachedPaint;
  ui.Image? _cachedFor;
  double? _cachedDpr;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? img = image;
    if (img == null) return;
    Paint? paint = _cachedPaint;
    if (paint == null ||
        !identical(_cachedFor, img) ||
        _cachedDpr != dpr) {
      paint = Paint()
        ..filterQuality = FilterQuality.low
        ..shader = ImageShader(
          img,
          TileMode.repeated,
          TileMode.repeated,
          Matrix4.diagonal3Values(1 / dpr, 1 / dpr, 1).storage,
        );
      _cachedPaint = paint;
      _cachedFor = img;
      _cachedDpr = dpr;
    }
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(ChatDoodlePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.dpr != dpr;
}
