import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/crash_reporting.dart';
import '../../data/offline_error.dart';
import '../../data/sticker_pack_sink.dart';
import '../../data/sticker_store.dart';
import '../../data/wastickers_import_service.dart'
    show StickerImageConverter, prepareStickerWebpForUpload;
import '../../design/widgets/app_filled_button.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';

/// نتيجة إنشاء ملصق: الحزمة اللي اتكتب فيها والمسار اللي اترفع.
class CreatedSticker {
  const CreatedSticker({required this.packId, required this.path});

  final String packId;
  final String path;
}

/// «إنشاء ملصق» من صورة في العارض: قص مربّع + معاينة + حفظ في «ملصقاتي».
///
/// الملصق بيتحفظ في نفس جداول الملصقات اللي شيت الملصقات بيقرا منها
/// (`sticker_packs` + `stickers` + `user_sticker_packs`)، فبيبان في الشيت
/// بعد الحفظ زي أي حزمة تانية.
class StickerEditorScreen extends StatefulWidget {
  const StickerEditorScreen({
    super.key,
    this.image,
    this.bytes,
    this.sink,
    this.ownerId,
    this.store,
    this.imageConverter,
    this.packName = myStickersPackName,
  }) : assert(image != null || bytes != null,
            'محرّر الملصق محتاج ملف أو بايتات الصورة');

  /// ملف الصورة الأصلية اللي العارض بيقدر يوصله (موبايل/ديسكتوب).
  final File? image;

  /// بايتات الصورة بدل الملف.
  ///
  /// على الويب مفيش `File`: المتصفح بيرجّع بايتات بس (`PickedMedia.bytes`،
  /// و`localFile` بيبقى null). قبل كده «إنشاء ملصق من صورة» على الويب كان
  /// بيقف على «مش قادر أجهّز الصورة» من غير ما يحاول.
  final Uint8List? bytes;

  /// خطّافات للاختبارات: من غيرها الشاشة بتستخدم Supabase الحقيقي.
  final StickerPackSink? sink;
  final String? ownerId;
  final StickerStore? store;
  final StickerImageConverter? imageConverter;

  /// اسم حزمة الملصقات الشخصية.
  final String packName;

  static const String myStickersPackName = 'ملصقاتي';

  /// مقاس الملصق النهائي (مربّع).
  static const int outputSize = 512;

  @override
  State<StickerEditorScreen> createState() => _StickerEditorScreenState();
}

class StickerCropGeometry {
  const StickerCropGeometry._();

  static double coverScale(Size image, double view) {
    if (view <= 0 || image.width <= 0 || image.height <= 0) return 1;
    final double byWidth = view / image.width;
    final double byHeight = view / image.height;
    return byWidth > byHeight ? byWidth : byHeight;
  }

  static Offset clampOffset({
    required Size image,
    required double view,
    required double zoom,
    required Offset offset,
  }) {
    final double scale = coverScale(image, view) * zoom;
    final double maxX =
        ((image.width * scale - view) / 2).clamp(0, double.infinity).toDouble();
    final double maxY = ((image.height * scale - view) / 2)
        .clamp(0, double.infinity)
        .toDouble();
    return Offset(
      offset.dx.clamp(-maxX, maxX).toDouble(),
      offset.dy.clamp(-maxY, maxY).toDouble(),
    );
  }

  static Rect sourceRect({
    required Size image,
    required double view,
    required double zoom,
    required Offset offset,
  }) {
    final double scale = coverScale(image, view) * zoom;
    if (scale <= 0) return Rect.zero;
    final double side = view / scale;
    final double maxLeft =
        (image.width - side).clamp(0, double.infinity).toDouble();
    final double maxTop =
        (image.height - side).clamp(0, double.infinity).toDouble();
    final double left =
        (image.width / 2 - view / (2 * scale) - offset.dx / scale)
            .clamp(0, maxLeft)
            .toDouble();
    final double top =
        (image.height / 2 - view / (2 * scale) - offset.dy / scale)
            .clamp(0, maxTop)
            .toDouble();
    return Rect.fromLTWH(left, top, side, side);
  }
}

class _StickerImageTooLargeException implements Exception {
  const _StickerImageTooLargeException();
}

class _StickerPacksReadException implements Exception {
  const _StickerPacksReadException();
}

class _StickerEditorScreenState extends State<StickerEditorScreen> {
  ui.Image? _image;
  String? _error;

  /// تكبير المستخدم فوق «غطّي المربع» (1 = أصغر تكبير بيغطي المربع).
  double _zoom = 1;

  /// إزاحة الصورة عن مركز المربع بالبكسل.
  Offset _offset = Offset.zero;

  bool _saving = false;

  /// ضلع مربع القص بالبكسل — بيتحسب في البناء وبيستخدم وقت الحفظ عشان
  /// المقاس اللي بيترسم بيه المستخدم هو نفسه اللي بيتقص.
  double _view = 0;

  @override
  void initState() {
    super.initState();
    _decode();
  }

  /// أطول ضلع بنفكّ عنده الصورة الداخلة.
  ///
  /// المحرّر بيرسم الملصق على [outputSize] (٥١٢) بس، فالملف الأصلي مالوش
  /// لازمة بكامل دقّته. قبل كده `instantiateImageCodec` كان بيفك الصورة
  /// بالحجم الكامل: صورة موبايل ١٢ ميجابكسل = ~٤٨ م.ب في الرام (RGBA)
  /// عشان نستخدم منها مربّع ٥١٢. الحد ده بيسيب هامش للزووم والتقصّ
  /// وبيمنع الانهيار على الصور الكبيرة.
  static const int maxDecodeSide = 2048;

  Future<void> _decode() async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      final Uint8List bytes =
          widget.bytes ?? await widget.image!.readAsBytes();
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final int w = descriptor.width;
      final int h = descriptor.height;
      final int longest = w > h ? w : h;
      // بنحدّ الضلع الأطول بس: تحديد الاتنين مع بعض بيمطّ الصورة وبيغيّر
      // نسبة أبعادها، وده بيخرّب القصّ.
      codec = longest > maxDecodeSide
          ? await descriptor.instantiateCodec(
              targetWidth: w >= h ? maxDecodeSide : null,
              targetHeight: h > w ? maxDecodeSide : null,
            )
          : await descriptor.instantiateCodec();
      final ui.FrameInfo frame = await codec.getNextFrame();
      if (!mounted) return;
      setState(() => _image = frame.image);
    } catch (error, stack) {
      // صورة تالفة نتيجة متوقعة؛ أي حاجة تانية (نوع غلط، فك ترميز رجع
      // فاضي) لازم تبان في التقارير.
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'sticker.decode');
      }
      if (!mounted) return;
      setState(() => _error = 'مش قادر أقرا الصورة دي.');
    } finally {
      // الوصف والكوديك بيتقفلوا بعد الفريم الأول: الصورة نفسها اتحلّت
      // خلاص، وسايبينهم معناه رام محجوزة على الفاضي.
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  double _cover(double view) {
    final ui.Image? img = _image;
    if (img == null) return 1;
    return StickerCropGeometry.coverScale(
      Size(img.width.toDouble(), img.height.toDouble()),
      view,
    );
  }

  /// حدود الإزاحة عشان الصورة تفضل مغطّية المربع (مفيش فراغ).
  Offset _clampOffset(Offset value, double view) {
    final ui.Image? img = _image;
    if (img == null) return Offset.zero;
    return StickerCropGeometry.clampOffset(
      image: Size(img.width.toDouble(), img.height.toDouble()),
      view: view,
      zoom: _zoom,
      offset: value,
    );
  }

  /// مستطيل الصورة اللي داخل المربع — هو اللي بيتقص.
  Rect _sourceRect(double view) {
    final ui.Image? img = _image;
    if (img == null) return Rect.zero;
    return StickerCropGeometry.sourceRect(
      image: Size(img.width.toDouble(), img.height.toDouble()),
      view: view,
      zoom: _zoom,
      offset: _offset,
    );
  }

  Future<Uint8List?> _renderSticker(double view) async {
    final ui.Image? img = _image;
    if (img == null) return null;
    const int size = StickerEditorScreen.outputSize;
    final Rect src = _sourceRect(view);
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);
    canvas.drawImageRect(
      img,
      src,
      Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      Paint()..filterQuality = FilterQuality.high,
    );
    final ui.Image out = await recorder.endRecording().toImage(size, size);
    final ByteData? data = await out.toByteData(format: ui.ImageByteFormat.png);
    out.dispose();
    return data?.buffer.asUint8List();
  }

  Future<void> _save(double view) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final Uint8List? bytes = await _renderSticker(view);
      if (bytes == null) throw StateError('no image');
      final CreatedSticker sticker = await _persist(bytes);
      if (!mounted) return;
      Navigator.of(context).pop(sticker);
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'sticker.save');
      }
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is _StickerImageTooLargeException
            ? 'الصورة كبيرة ومقدرناش نضغطها للحجم المطلوب.'
            : error is _StickerPacksReadException
                ? 'مش قادرين نقرأ حزم ملصقاتك. جرّب تاني.'
                : 'مقدرناش نحفظ الملصق. جرّب تاني.';
      });
    }
  }

  Future<CreatedSticker> _persist(Uint8List bytes) async {
    final StickerPackSink sink = widget.sink ?? SupabaseStickerPackSink();
    final String uid =
        widget.ownerId ?? (Supabase.instance.client.auth.currentUser?.id ?? '');
    if (uid.isEmpty) throw StateError('not signed in');
    final Uint8List? webp = await prepareStickerWebpForUpload(
      bytes,
      converter: widget.imageConverter,
    );
    if (webp == null) throw const _StickerImageTooLargeException();

    // حزمة «ملصقاتي» بتتعمل مرة واحدة، وبعد كده الملصقات بتتضاف عليها.
    final StickerStore store = widget.store ?? StickerStore();
    String? packId;
    int position = 0;
    final List<StickerPack> packs;
    try {
      packs = await store.installedPacks();
    } catch (error, stack) {
      if (!isOfflineError(error)) {
        CrashReporting.record(error, stack, reason: 'sticker.packs');
      }
      throw const _StickerPacksReadException();
    }
    for (final StickerPack pack in packs) {
      if (pack.name == widget.packName && pack.ownerId == uid) {
        packId = pack.id;
        position = nextStickerPosition(pack.stickers);
        break;
      }
    }
    final bool fresh = packId == null;
    packId ??= await sink.createPack(
      ownerId: uid,
      name: widget.packName,
      publisher: widget.packName,
    );

    final String path =
        '$uid/$packId/${DateTime.now().millisecondsSinceEpoch}.webp';
    var uploaded = false;
    try {
      await sink.uploadSticker(
        path: path,
        bytes: webp,
        contentType: 'image/webp',
      );
      uploaded = true;
      await sink.attachPack(userId: uid, packId: packId);
      await sink.insertStickers(rows: <Map<String, dynamic>>[
        <String, dynamic>{
          'pack_id': packId,
          'path': path,
          'position': position,
          'emojis': '',
        },
      ]);
    } catch (_) {
      if (uploaded) {
        try {
          await sink.removeFiles(paths: <String>[path]);
        } catch (e) {
          debugPrint('sticker file cleanup failed: $e');
        }
      }
      if (fresh) {
        // حزمة اتعملت في النداء ده وملصقها فشل: بنشيلها بدل ما تسيب حزمة فاضية.
        try {
          await sink.deletePack(packId: packId);
        } catch (e) {
          // تنضيف best-effort: لو مسح الحزمة فشل، الخطأ الأصلي هو المهم —
          // بنسجّله ونكمل ونرمي اللي فوق.
          debugPrint('sticker pack cleanup failed: $e');
        }
      }
      rethrow;
    }
    return CreatedSticker(packId: packId, path: path);
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    return PopScope(
      canPop: !_saving,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop && _saving && mounted) {
          setState(
              () => _error = 'جاري حفظ الملصق. استنى لحد ما نأكد النتيجة.');
        }
      },
      child: Scaffold(
        backgroundColor: c.mediaCanvas,
        appBar: AppBar(
          backgroundColor: c.mediaCanvas,
          foregroundColor: c.onMedia,
          elevation: 0,
          title: const Text('إنشاء ملصق'),
        ),
        body: SafeArea(
          child: Column(
            children: <Widget>[
              Expanded(
                child: Center(
                  child:
                      _image == null ? _loading(context) : _cropArea(context),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: context.spacing.lg),
                  child: Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: context.typography.body.copyWith(color: c.danger),
                  ),
                ),
              _controls(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _loading(BuildContext context) {
    if (_error != null) {
      return Icon(
        Icons.broken_image_outlined,
        color: context.colors.onMediaDim,
        size: context.sizes.iconXxl,
      );
    }
    return CircularProgressIndicator(color: context.colors.accentGold);
  }

  Widget _cropArea(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints box) {
        final double view = box.biggest.shortestSide;
        _view = view;
        final ui.Image img = _image!;
        final double k = _cover(view) * _zoom;
        return SizedBox(
          width: view,
          height: view,
          child: ClipRect(
            child: Stack(
              alignment: Alignment.center,
              children: <Widget>[
                GestureDetector(
                  onPanUpdate: (DragUpdateDetails d) {
                    setState(() {
                      _offset = _clampOffset(_offset + d.delta, view);
                    });
                  },
                  child: Transform.translate(
                    offset: _offset,
                    child: SizedBox(
                      width: img.width * k,
                      height: img.height * k,
                      child: RawImage(image: img, fit: BoxFit.fill),
                    ),
                  ),
                ),
                // إطار القص: بيتقفل على المربع مهما كانت الصورة.
                // خط رفيع ٣٠٪ أبيض كان بيختفي فوق الصور الفاتحة وفوق
                // الخلفية الغامقة، فبقى خط + أربع زوايا واضحة.
                IgnorePointer(
                  child: CustomPaint(
                    painter: _CropFramePainter(
                      color: context.colors.onMedia,
                      line: context.sizes.borderWidth,
                    ),
                    child: const SizedBox.expand(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _controls(BuildContext context) {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        context.spacing.lg,
        context.spacing.md,
        context.spacing.lg,
        context.spacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.zoom_out, color: context.colors.onMediaDim),
              Expanded(
                child: Slider(
                  value: _zoom,
                  min: 1,
                  max: 3,
                  onChanged: _image == null
                      ? null
                      : (double v) => setState(() {
                            _zoom = v;
                            _offset = _clampOffset(_offset, _view);
                          }),
                ),
              ),
              Icon(Icons.zoom_in, color: context.colors.onMediaDim),
            ],
          ),
          SizedBox(height: context.spacing.sm),
          SizedBox(
            width: double.infinity,
            child: AppFilledButton(
              key: const ValueKey<String>('sticker-save'),
              onPressed: _saving || _image == null ? null : () => _save(_view),
              child: _saving
                  ? SizedBox(
                      width: context.sizes.iconMd,
                      height: context.sizes.iconMd,
                      child: const CircularProgressIndicator(
                        strokeWidth: Sizes.spinnerStroke,
                      ),
                    )
                  : const Text('حفظ'),
            ),
          ),
        ],
      ),
    );
  }
}

/// إطار مربع القص: خط خارجي خفيف + أربع زوايا سميكة عشان المستخدم يشوف
/// حدود الملصق بوضوح فوق أي صورة.
class _CropFramePainter extends CustomPainter {
  const _CropFramePainter({required this.color, required this.line});

  final Color color;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double inset = line / 2;
    final Paint thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line
      ..color = color.withValues(alpha: Opacities.a35);
    final Paint thick = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = line * 2
      ..strokeCap = StrokeCap.square
      ..color = color;

    canvas.drawRect((Offset.zero & size).deflate(inset), thin);

    final double len = (w < h ? w : h) * 0.12;
    void bracket(Offset p, double dx, double dy) {
      canvas.drawLine(p, p + Offset(dx * len, 0), thick);
      canvas.drawLine(p, p + Offset(0, dy * len), thick);
    }

    bracket(Offset(inset, inset), 1, 1);
    bracket(Offset(w - inset, inset), -1, 1);
    bracket(Offset(inset, h - inset), 1, -1);
    bracket(Offset(w - inset, h - inset), -1, -1);
  }

  @override
  bool shouldRepaint(_CropFramePainter old) =>
      old.color != color || old.line != line;
}
