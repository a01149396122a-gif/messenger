import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show SchedulerPhase;

import '../../data/media_cache.dart';
import '../../theme/tokens.dart';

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

  /// مقاس البلاطة بالـdp. 480: على 340 كان التكرار بيبان كشبكة ضيقة على
  /// 412 (الخلفية بتتقرأ كـwallpaper مش كنسيج)، وواتساب بيكرر على مساحة
  /// أوسع من كده بكتير.
  static const double size = 480;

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

  static double _rand(int seed) {
    final int x = (seed * 1103515245 + 12345) & 0x7fffffff;
    return (x % 10000) / 10000;
  }

  static void _glyph(
    Canvas canvas,
    IconData icon,
    double x,
    double y,
    double sizeDp,
    double angle,
    Paint paint,
  ) {
    final TextPainter tp = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: AppFonts.iconFamily, // design-lint: ok (عيلة أيقونات ماتيريال من التوكن)
          package: icon.fontPackage,
          fontSize: sizeDp,
          color: paint.color,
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
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final Paint solid = Paint()..color = color;

    const List<IconData> motifs = <IconData>[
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
      Icons.phone_outlined,
      Icons.videocam_outlined,
      Icons.alarm_outlined,
      Icons.calculate_outlined,
      Icons.star_border_rounded,
    ];

    // 1) الرسومات الكبيرة على شبكة متزحزحة مهزوزة.
    const double cell = Sizes.doodleCell;
    final int cols = (t / cell).ceil() + 1;
    final int rows = (t / cell).ceil() + 1;
    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final int seed = r * 1013 + c * 7919;
        final double rowShift = (r.isEven ? 0 : cell / 2);
        final double x = c * cell +
            rowShift +
            (_rand(seed + 3) - 0.5) * 12 +
            6;
        final double y = r * cell + (_rand(seed + 5) - 0.5) * 12 + 6;
        final double glyph =
            Sizes.doodleGlyphMin + _rand(seed + 11) * Sizes.doodleGlyphRange;
        final double angle = (_rand(seed + 17) - 0.5) * 1.57; // ±45°
        final IconData icon =
            motifs[(_rand(seed) * motifs.length).floor() % motifs.length];
        // الرسمة اللي على الحرف بتترسم كمان على الناحية التانية، فالبلاطة
        // تتكرر من غير قطع.
        for (final Offset shift in <Offset>[
          Offset.zero,
          const Offset(-t, 0),
          const Offset(t, 0),
          const Offset(0, -t),
          const Offset(0, t),
        ]) {
          final Offset p = Offset(x, y) + shift;
          if (p.dx < -40 || p.dx > t + 40 || p.dy < -40 || p.dy > t + 40) {
            continue;
          }
          _glyph(canvas, icon, p.dx, p.dy, glyph, angle, solid);
        }
      }
    }

    // 2) الحشو الصغير: نجوم، نقط، مموّج، قلوب — أكتر من الرسومات.
    const double accent = Sizes.doodleAccentCell;
    final int aCols = (t / accent).ceil() + 1;
    final int aRows = (t / accent).ceil() + 1;
    for (int r = 0; r < aRows; r++) {
      for (int c = 0; c < aCols; c++) {
        final int seed = r * 733 + c * 433;
        final double roll = _rand(seed);
        if (roll > 0.62) continue;
        final double x = c * accent + (_rand(seed + 3) - 0.5) * accent;
        final double y = r * accent + (_rand(seed + 9) - 0.5) * accent;
        for (final Offset shift in <Offset>[
          Offset.zero,
          const Offset(-t, 0),
          const Offset(t, 0),
          const Offset(0, -t),
          const Offset(0, t),
        ]) {
          final Offset p = Offset(x, y) + shift;
          if (p.dx < -12 || p.dx > t + 12 || p.dy < -12 || p.dy > t + 12) {
            continue;
          }
          if (roll < 0.42) {
            canvas.drawCircle(p, 1.2 + _rand(seed + 5) * 0.6, solid);
          } else if (roll < 0.62) {
            _star4(canvas, p, 2.4 + _rand(seed + 7) * 1.2, stroke);
          } else if (roll < 0.72) {
            _squiggle(canvas, p, 2.2, stroke);
          } else {
            _heart(canvas, p, 2.6, stroke);
          }
        }
      }
    }
  }
}

/// بترسم البلاطة المتكررة. لو الصورة لسه بتترسم، مفيش رسم (الخلفية اللون بس).
class ChatDoodlePainter extends CustomPainter {
  const ChatDoodlePainter({required this.image, required this.dpr});

  final ui.Image? image;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final ui.Image? img = image;
    if (img == null) return;
    final Paint paint = Paint()
      ..filterQuality = FilterQuality.low
      ..shader = ImageShader(
        img,
        TileMode.repeated,
        TileMode.repeated,
        Matrix4.diagonal3Values(1 / dpr, 1 / dpr, 1).storage,
      );
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(ChatDoodlePainter oldDelegate) =>
      oldDelegate.image != image || oldDelegate.dpr != dpr;
}
