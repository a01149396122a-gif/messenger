import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// الجزء المربع اللي هيتقص من الصورة الأصلية.
///
/// [childSize] هو مقاس الصورة وهي معروضة جوه الـ InteractiveViewer
/// (مقاس الغلاف: أصغر بُعد = عرض الشاشة)، و[transform] هو تحويل
/// المستخدم (تكبير/سحب). بنعكس التحويل عشان نعرف المربع ده في إحداثيات
/// الصورة المعروضة، وبعدين بنحوّله لبكسلات الصورة الأصلية.
Rect squareSourceRect({
  required Size imageSize,
  required Size childSize,
  required Size viewportSize,
  required Matrix4 transform,
}) {
  final inverted = Matrix4.inverted(transform);
  final rect = MatrixUtils.transformRect(
    inverted,
    Offset.zero & viewportSize,
  );
  final scaleX = imageSize.width / childSize.width;
  final scaleY = imageSize.height / childSize.height;
  var left = rect.left * scaleX;
  var top = rect.top * scaleY;
  var width = rect.width * scaleX;
  var height = rect.height * scaleY;

  // حدود الصورة: أي خروج عنها بيطلع مربع أسود في الصورة النهائية.
  if (left < 0) left = 0;
  if (top < 0) top = 0;
  if (left + width > imageSize.width) width = imageSize.width - left;
  if (top + height > imageSize.height) height = imageSize.height - top;
  // القص مربع: بناخد أصغر بُعد عشان ما نمدّدش الصورة.
  final side = width < height ? width : height;
  if (side <= 0) {
    return Rect.fromLTWH(0, 0, imageSize.width, imageSize.height);
  }
  return Rect.fromLTWH(left, top, side, side);
}

/// بيرسم الجزء المحدد في مربع [size]×[size] ويرجّعه PNG.
Future<Uint8List> renderSquareCrop(
  ui.Image image,
  Rect source, {
  int size = 512,
}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawImageRect(
    image,
    source,
    Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
    Paint()..filterQuality = FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final cropped = await picture.toImage(size, size);
  final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
  picture.dispose();
  cropped.dispose();
  if (data == null) {
    throw StateError('crop failed');
  }
  return data.buffer.asUint8List();
}

/// شاشة قص مربع: الصورة بتتغطّي المربع، والمستخدم بيكبّر ويسحب،
/// واللي جوه المربع هو اللي بيتقص. بترجّع PNG مربع ٥١٢×٥١٢.
class AvatarCropScreen extends StatefulWidget {
  const AvatarCropScreen({
    super.key,
    required this.bytes,
    this.title = 'صورة البروفايل',
  });

  final Uint8List bytes;

  /// عنوان الشاشة. نفس الشاشة بتستخدم لصورة البروفايل وصورة المجموعة،
  /// فالعنوان بيتحدد من اللي فاتحها — كان ثابت «صورة البروفايل» حتى لما
  /// تتفتح من صورة مجموعة.
  final String title;

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final TransformationController _controller = TransformationController();
  ui.Image? _image;
  Size _viewport = Size.zero;
  bool _ready = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  @override
  void dispose() {
    _controller.dispose();
    _image?.dispose();
    super.dispose();
  }

  Future<void> _decode() async {
    final codec = await ui.instantiateImageCodec(widget.bytes);
    final frame = await codec.getNextFrame();
    if (!mounted) return;
    setState(() {
      _image = frame.image;
      _ready = true;
    });
  }

  /// مقاس الصورة المعروضة: بتتغطّي المربع بالكامل (cover)، فمفيش فراغات
  /// في الأطراف وقت السحب.
  Size _childSize(Size viewport) {
    final image = _image;
    if (image == null || viewport.width <= 0 || viewport.height <= 0) {
      return Size.zero;
    }
    final coverX = viewport.width / image.width;
    final coverY = viewport.height / image.height;
    final cover = coverX > coverY ? coverX : coverY;
    return Size(image.width * cover, image.height * cover);
  }

  void _center(Size child) {
    if (_viewport == Size.zero || child == Size.zero) return;
    final dx = (_viewport.width - child.width) / 2;
    final dy = (_viewport.height - child.height) / 2;
    _controller.value = Matrix4.identity()..translate(dx, dy);
  }

  Future<void> _done() async {
    final image = _image;
    if (image == null || _busy) return;
    setState(() => _busy = true);
    try {
      final child = _childSize(_viewport);
      final source = squareSourceRect(
        imageSize: Size(image.width.toDouble(), image.height.toDouble()),
        childSize: child,
        viewportSize: _viewport,
        transform: _controller.value,
      );
      final png = await renderSquareCrop(image, source);
      if (!mounted) return;
      Navigator.of(context).pop(png);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('مش قادر أقص الصورة دي، جرّب صورة تانية.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlockSemantics(
      child: Scaffold(
      backgroundColor: context.colors.mediaCanvas,
      appBar: AppBar(
        backgroundColor: context.colors.mediaCanvas,
        foregroundColor: context.colors.onMedia,
        elevation: 0,
        title: Text(
          widget.title,
          style: context.typography.pageTitle.copyWith(
            color: context.colors.onMedia,
          ),
        ),
        actions: <Widget>[
          SizedBox(
            width: Sizes.touchTargetMin,
            height: Sizes.touchTargetMin,
            child: IconButton(
              tooltip: 'تم',
              onPressed: _busy ? null : _done,
              icon: Icon(
                Icons.check_rounded,
                size: Sizes.iconLg,
                color: _busy
                    ? context.colors.onMedia.withValues(alpha: Opacities.a54)
                    : context.colors.onMedia,
              ),
            ),
          ),
          SizedBox(width: Space.u8),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.maxWidth < constraints.maxHeight
                ? constraints.maxWidth
                : constraints.maxHeight;
            final viewport = Size(side, side);
            if (_viewport != viewport) {
              _viewport = viewport;
              final child = _childSize(viewport);
              if (_ready && child != Size.zero) {
                // التوسيط بيحصل بعد أول إطار، عشان الـ controller يكون
                // اتوصّل بالودجت.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _controller.value == Matrix4.identity()) {
                    _center(child);
                  }
                });
              }
            }
            return Center(
              child: Container(
                width: side,
                height: side,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: context.colors.accentGold,
                    width: Sizes.focusBorderWidth,
                  ),
                ),
                child: ClipOval(
                child: !_ready || _image == null
                    ? Center(
                        child: SizedBox(
                          width: Sizes.iconXl,
                          height: Sizes.iconXl,
                          child: CircularProgressIndicator(
                            strokeWidth: Sizes.focusBorderWidth,
                            color: context.colors.accentGold,
                          ),
                        ),
                      )
                    : ClipRect(
                        child: InteractiveViewer(
                          transformationController: _controller,
                          constrained: false,
                          minScale: 1,
                          maxScale: 4,
                          boundaryMargin: EdgeInsets.zero,
                          child: SizedBox(
                            width: _childSize(viewport).width,
                            height: _childSize(viewport).height,
                            child: RawImage(
                              image: _image,
                              fit: BoxFit.fill,
                              filterQuality: FilterQuality.medium,
                            ),
                          ),
                        ),
                      ),
                ),
              ),
            );
          },
        ),
      ),
      // الشريط السفلي: حد علوي رفيع على الميديا، «إلغاء» و«حفظ».
      bottomNavigationBar: Container(
        padding: EdgeInsetsDirectional.fromSTEB(
          Space.u16,
          Space.u12,
          Space.u16,
          Space.u12 + MediaQuery.paddingOf(context).bottom,
        ),
        decoration: BoxDecoration(
          color: context.colors.mediaCanvas,
          border: Border(
            top: BorderSide(
              color: context.colors.onMediaSoft,
              width: Sizes.dividerThickness,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              // الإطار المعروض دايرة (ClipOval + CircleBorder)، فالإرشاد
              // بيقول «الدايرة» مش «المربع» — المربع هو المساحة اللي الصورة
              // بتتقص منها، ومش اللي المستخدم شايفه.
              'كبّر أو اسحب لحد ما الصورة تبان جوه الدايرة',
              textAlign: TextAlign.center,
              style: context.typography.subtitle.copyWith(
                color: context.colors.onMediaDim,
              ),
            ),
            SizedBox(height: Space.u12),
            Row(
              children: <Widget>[
                Expanded(
                  child: SizedBox(
                    height: Sizes.touchTargetMin,
                    child: TextButton(
                      onPressed: _busy ? null : () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: context.colors.onMedia,
                      ),
                      child: const Text('إلغاء'),
                    ),
                  ),
                ),
                SizedBox(width: Space.u12),
                Expanded(
                  child: SizedBox(
                    height: Sizes.touchTargetMin,
                    child: FilledButton(
                      onPressed: _busy ? null : _done,
                      style: FilledButton.styleFrom(
                        backgroundColor: context.colors.accentGold,
                        foregroundColor: context.colors.onAccentGold,
                        shape: const StadiumBorder(),
                        textStyle: context.texts.labelLarge
                            ?.merge(context.typography.button),
                      ),
                      child: _busy
                          ? SizedBox(
                              width: Sizes.iconMd,
                              height: Sizes.iconMd,
                              child: CircularProgressIndicator(
                                strokeWidth: Sizes.focusBorderWidth,
                                color: context.colors.onAccentGold,
                              ),
                            )
                          : const Text('حفظ'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      ),
    );
  }
}
