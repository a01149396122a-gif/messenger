import 'dart:ui' as ui;
import 'dart:io';

import 'package:flutter/material.dart';

import '../../data/chat_wallpaper_store.dart';
import '../../domain/models/chat_wallpaper.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'chat_doodle_painter.dart';

/// طبقة خلفية المحادثة.
///
/// بتتحط **تحت** القايمة جوه Stack، مش حوالين الفقاعات: كده السكرول
/// والكتابة مش بيعيدوا رسم الخلفية، والخلفية لو اتغيرت بتعيد رسم نفسها بس.
///
/// مفيش Blur حي (BackdropFilter) خلف قايمة بتسكرول — بياكل الإطارات على
/// أجهزة متوسطة. التعتيم لون مسطح، والنقش مرسوم بـ CustomPaint (مفيش أصل
/// صورة، فمفيش حجم زيادة في الـ APK ولا فك ترميز).
class ChatWallpaperLayer extends StatelessWidget {
  const ChatWallpaperLayer({
    super.key,
    required this.wallpaper,
    this.store,
  });

  final ChatWallpaper wallpaper;
  final ChatWallpaperStore? store;

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(child: _build(context));
  }

  Widget _build(BuildContext context) {
    switch (wallpaper.kind) {
      case WallpaperKind.inherit:
        // الخلفية الافتراضية: لون الشات + نقش رموز رفيع باهت. اللون من
        // الباليت عشان يتغير مع الوضع من غير شرط هنا.
        final chat = AppChatColors.of(context);
        // الباليت اللي نقشها مقفول (زي أسود واتساب) بتطلع لون صافي
        // من غير رموز — المستخدم طلب أسود خالص مش أسود منقّط.
        if (!context.p.doodle) {
          return ColoredBox(color: chat.chatBackground);
        }
        return Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: chat.chatBackground),
            // الغامق: **أبيض نقي** بشفافية 0.075 — لون نص الوارد المخضرّ
            // كان بيخلي النقش باهت عن واتساب (تغطية 8% مقابل 13%).
            DoodleWallpaper(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFFFFFFFF) // design-lint: ok (حبر النقش)
                      .withValues(
                          alpha: context.p.doodleAlpha ?? Sizes.doodleAlphaDark)
                  : chat.incomingText.withValues(alpha: Sizes.doodleAlphaLight),
            ),
          ],
        );
      case WallpaperKind.solid:
        // الافتراضي لازم ييجي من باليت الشات (نهاري/ليلي)، مش من توكنز
        // الوضع الغامق: كان بيرجّع #0B141A في الفاتح، ومع التعتيم 0.45
        // بيطلع #020403 — خلفية سودا في وضع فاتح.
        final fallback = AppChatColors.of(context).chatBackground;
        if (_parseOrNull(wallpaper.colorA) == null) {
          return ColoredBox(color: fallback);
        }
        return _dimmed(
          context,
          ColoredBox(color: _parse(wallpaper.colorA, fallback)),
        );
      case WallpaperKind.gradient:
        final fallback = AppChatColors.of(context).chatBackground;
        final a = _parse(wallpaper.colorA, context.colors.surface);
        final b = _parse(wallpaper.colorB, fallback);
        return _dimmed(
          context,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[a, b],
              ),
            ),
            child: const SizedBox.expand(),
          ),
        );
      case WallpaperKind.doodle:
        final base =
            _parse(wallpaper.colorA, AppChatColors.of(context).chatBackground);
        return _dimmed(
          context,
          CustomPaint(
            painter: _DoodlePainter(
                base,
                context.colors.onMedia
                    .withValues(alpha: Sizes.doodleAlphaCustom)),
            child: const SizedBox.expand(),
          ),
        );
      case WallpaperKind.customLocal:
        return _dimmed(
            context, _CustomImage(sha256: wallpaper.sha256, store: store));
    }
  }

  /// تعتيم فوق الخلفية — الفقاعات غامقة، فمن غير تعتيم الصورة ممكن
  /// تخلّي النص غير مقروء.
  Widget _dimmed(BuildContext context, Widget child) {
    if (wallpaper.dim <= 0) return child;
    // التعتيم للوضع الغامق بس. في الفاتح كان بيترسم فوق كل خلفية ويحوّل
    // أي لون باستيل لرمادي غامق (٢٢٨،٢٣٤،٢٢٦ → ١٢٧،١٢٨،١٢٤ يعني ×٠.٥٥)،
    // والفقاعات في الفاتح فاتحة أصلًا فمش محتاجة تعتيم.
    if (Theme.of(context).brightness != Brightness.dark) return child;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        IgnorePointer(
          child: ColoredBox(
            color: context.colors.mediaScrim
                .withValues(alpha: wallpaper.dim.clamp(0.0, 0.85)),
          ),
        ),
      ],
    );
  }

  /// نفس تحليل [_parse] بس بترجّع null لو القيمة مش لون سليم، عشان نعرف
  /// نفرّق بين «فيه لون» و«مفيش لون» قبل ما نعتّم.
  static Color? _parseOrNull(String? hex) {
    if (hex == null) return null;
    final cleaned = hex.replaceAll('#', '');
    if (cleaned.length != 6) return null;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return null;
    return Color(0xFF000000 |
        value); // design-lint: ok (بناء لون من HEX المستخدم) (بناء لون من HEX المستخدم)
  }

  static Color _parse(String? hex, Color fallback) {
    if (hex == null) return fallback;
    final cleaned = hex.replaceAll('#', '');
    if (cleaned.length != 6) return fallback;
    final value = int.tryParse(cleaned, radix: 16);
    if (value == null) return fallback;
    return Color(
        0xFF000000 | value); // design-lint: ok (بناء لون من HEX المستخدم)
  }
}

class _CustomImage extends StatefulWidget {
  const _CustomImage({required this.sha256, this.store});

  final String? sha256;
  final ChatWallpaperStore? store;

  @override
  State<_CustomImage> createState() => _CustomImageState();
}

class _CustomImageState extends State<_CustomImage> {
  Future<File?>? _future;

  /// آخر خلفية اترسمت: بتفضل ظاهرة لحد ما البديل يجهز.
  File? _shown;

  @override
  void initState() {
    super.initState();
    _future = _resolve();
  }

  @override
  void didUpdateWidget(_CustomImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sha256 != widget.sha256) _future = _resolve();
  }

  Future<File?> _resolve() async {
    final sha = widget.sha256;
    if (sha == null || sha.isEmpty) return null;
    final store = widget.store ?? ChatWallpaperStore();
    return store.customImageFile(sha);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<File?>(
      future: _future,
      builder: (context, snapshot) {
        final loaded = snapshot.data;
        if (loaded != null) _shown = loaded;
        final file = loaded ??
            (snapshot.connectionState == ConnectionState.waiting
                ? _shown
                : null);
        if (file == null) {
          return ColoredBox(color: context.colors.chatCanvas);
        }
        final media = MediaQuery.of(context);
        final width = (media.size.width * media.devicePixelRatio).round();
        return Image.file(
          file,
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          // فك الترميز بعرض الشاشة مش بحجم الصورة الأصلي: صورة 12 ميجا
          // بكسل كانت بتاخد ~48 ميجا في الذاكرة.
          cacheWidth: width,
          errorBuilder: (context, error, stack) =>
              ColoredBox(color: context.colors.chatCanvas),
        );
      },
    );
  }
}

/// نقاط خفيفة على خلفية غامقة — بديل بلا أصل صورة.
class _DoodlePainter extends CustomPainter {
  _DoodlePainter(this.base, this.dotColor);

  final Color base;
  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    final dot = Paint()..color = dotColor;
    const step = 34.0;
    for (double y = step / 2; y < size.height; y += step) {
      for (double x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 1.6, dot);
      }
    }
  }

  @override
  bool shouldRepaint(_DoodlePainter oldDelegate) => oldDelegate.base != base;
}

/// بيرسم بلاطة النقش مرة واحدة لكل (لون، كثافة بكسلات) وبعدها بيكرّرها.
/// الرسم نفسه بيحصل برة الـpaint، فالسكرول مش بيعيد بناء النقش.
class DoodleWallpaper extends StatefulWidget {
  const DoodleWallpaper({super.key, required this.color});

  final Color color;

  @override
  State<DoodleWallpaper> createState() => _DoodleWallpaperState();
}

class _DoodleWallpaperState extends State<DoodleWallpaper> {
  ui.Image? _image;
  double _dpr = 1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureImage();
  }

  @override
  void didUpdateWidget(DoodleWallpaper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.color != widget.color) _ensureImage();
  }

  @override
  void dispose() {
    // آخر راسم بيسيب الصورة: لو كانت مستنية تتحرّر بتتحرّر هنا.
    final ui.Image? image = _image;
    _image = null;
    if (image != null) DoodleTile.release(image);
    super.dispose();
  }

  void _ensureImage() {
    final double dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1;
    if (_image != null && dpr == _dpr) return;
    _dpr = dpr;
    final Color color = widget.color;
    final double requestedDpr = dpr;
    DoodleTile.image(color: color, devicePixelRatio: dpr).then((ui.Image img) {
      // بنقول للبلاطة إن الراسم ده شايل الصورة، والقديمة بتتساب — عشان
      // ما تتحرّرش وهي لسه بتترسم.
      DoodleTile.retain(img);
      final ui.Image? previous = _image;
      // dpr كمان: نتيجة طلبت لكثافة قديمة ما تتحطش بعد تغيير الكثافة.
      if (!mounted || widget.color != color || requestedDpr != _dpr) {
        DoodleTile.release(img);
        return;
      }
      setState(() => _image = img);
      if (previous != null) DoodleTile.release(previous);
    });
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: ChatDoodlePainter(image: _image, dpr: _dpr),
    );
  }
}
