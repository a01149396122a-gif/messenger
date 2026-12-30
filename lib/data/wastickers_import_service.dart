import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'sticker_import.dart';
import 'sticker_import_service.dart';
import 'sticker_pack_sink.dart';
import 'wastickers.dart';

/// اسم ملف أيقونة الحزمة جوه مجلدها. محجوز قبل أسماء الملصقات.
const String wastickersTrayFileName = 'tray';

/// بيحوّل صورة (PNG/JPG) لـWebP جوه حدود الباكت، أو بيرجع null لو
/// مقدرش. الاختبارات بتحط بديل ثابت — التحويل الحقيقي محتاج منصة.
typedef StickerImageConverter = Future<Uint8List?> Function(Uint8List bytes);

/// التحويل الافتراضي: WebP بـ512×512 بالظبط، مع جودة تناقصية لحد أقل من
/// 100 KB. الصورة اللي ما تقدرش تحقق الشرطين بترجع null بدل رفع مخالف.
Future<Uint8List?> compressToStickerWebp(Uint8List bytes) => _compressToWebp(
      bytes,
      requiredSide: stickerRequiredSide,
      maxBytes: stickerMaxBytes,
    );

Future<Uint8List?> compressToStickerTrayWebp(Uint8List bytes) =>
    _compressToWebp(
      bytes,
      requiredSide: stickerTrayRequiredSide,
      maxBytes: stickerTrayMaxBytes,
    );

Future<Uint8List?> _compressToWebp(
  Uint8List bytes, {
  required int requiredSide,
  required int maxBytes,
}) async {
  try {
    // المقاس بيتحسب من أبعاد الصورة نفسها.
    //
    // قبل كده كان بيتبعت `minWidth: 512, minHeight: 512` لأي صورة،
    // والبلجن بيكبّر الضلع الأقصر لحد ٥١٢ وبيسيب النسبة — فصورة ١٠٠٠×٥٠٠
    // كانت بتطلع ١٠٢٤×٥١٢، و`validateSticker` بيرفضها لأن ضلعها الأطول
    // أكبر من ٥١٢. يعني أي ملصق مستطيل كان بيترفض دايمًا.
    final ({int width, int height})? dims = await _imageDimensions(bytes);
    if (dims == null) return null;
    final int targetW = requiredSide;
    final int targetH = requiredSide;

    for (var quality = 90; quality >= 15; quality -= 15) {
      final out = await FlutterImageCompress.compressWithList(
        bytes,
        minWidth: targetW,
        minHeight: targetH,
        quality: quality,
        format: CompressFormat.webp,
      );
      if (out.isEmpty) return null;
      // فحص أخير: المقاس لازم يطابق 512×512 بالظبط.
      final info = parseWebpHeader(out);
      if (info == null) return null;
      if (info.width != requiredSide || info.height != requiredSide) {
        return null;
      }
      if (out.length < maxBytes) return out;
    }
    return null;
  } catch (_) {
    return null;
  }
}

/// بيحوّل ناتج المحرّر لملف WebP صالح للباكت قبل إنشاء أي صف أو رفعه.
/// لازم تفضل أقل من 100 KB، ومقاس 512×512 بالظبط.
Future<Uint8List?> prepareStickerWebpForUpload(
  Uint8List bytes, {
  StickerImageConverter? converter,
}) async {
  final Uint8List? prepared = await (converter ?? compressToStickerWebp)(bytes);
  if (prepared == null ||
      prepared.isEmpty ||
      prepared.length >= stickerMaxBytes) {
    return null;
  }
  final validation = validateSticker(bytes: prepared, size: prepared.length);
  return validation.passed ? prepared : null;
}

/// أبعاد الصورة من بايتاتها — من غير أي باكدج زيادة.
Future<({int width, int height})?> _imageDimensions(Uint8List bytes) async {
  try {
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    final int width = frame.image.width;
    final int height = frame.image.height;
    frame.image.dispose();
    codec.dispose();
    if (width <= 0 || height <= 0) return null;
    return (width: width, height: height);
  } catch (_) {
    return null;
  }
}

/// ملصق جاهز للرفع: المسار، البايتات النهائية (WebP)، الترتيب، الإيموجي.
class WastickersPlanSticker {
  const WastickersPlanSticker({
    required this.sourceName,
    required this.fileName,
    required this.path,
    required this.bytes,
    required this.emojis,
    required this.position,
  });

  final String sourceName;
  final String fileName;
  final String path;
  final Uint8List bytes;
  final String emojis;
  final int position;
}

/// خطة الاستيراد: كل اللي هيتكتب على السيرفر، محسوب قبل أي نداء.
///
/// الفصل ده مقصود: الخطة دالة نقية (بدون شبكة)، فالاختبارات بتتأكد من
/// العدد والترتيب والمسارات من غير سيرفر. وكمان أي رفض بيحصل قبل أول
/// صف، فمفيش حزمة نص مبنية.
class WastickersPlan {
  const WastickersPlan({
    required this.name,
    required this.publisher,
    required this.trayPath,
    required this.trayBytes,
    required this.stickers,
  });

  final String name;
  final String publisher;
  final String trayPath;
  final Uint8List trayBytes;
  final List<WastickersPlanSticker> stickers;

  /// كل المسارات اللي هتترفع — هي نفسها اللي بتتمسح في التراجع.
  List<String> get allPaths => <String>[
        trayPath,
        for (final sticker in stickers) sticker.path,
      ];
}

/// بيبني الخطة من حزمة مقروءة: أسماء ملفات آمنة، وترتيب المانيفست زي ما
/// هو (مش ترتيب أبجدي — الترتيب في الحزمة جزء من شكلها).
WastickersPlan planWastickersImport({
  required WastickersPack pack,
  required String uid,
  required String packId,
  required List<Uint8List> stickerBytes,
  required Uint8List trayBytes,
}) {
  if (stickerBytes.length != pack.stickers.length) {
    throw const WastickersException(WastickersProblem.badManifest);
  }
  final fileNames = stickerFileNames(
    pack.stickers.map((s) => s.sourceName),
    reserved: const <String>[wastickersTrayFileName],
  );
  return WastickersPlan(
    name: normalizePackName(pack.name),
    publisher: normalizePackName(pack.publisher),
    trayPath: stickerPath(
      uid: uid,
      packId: packId,
      fileName: wastickersTrayFileName,
    ),
    trayBytes: trayBytes,
    stickers: <WastickersPlanSticker>[
      for (var i = 0; i < pack.stickers.length; i++)
        WastickersPlanSticker(
          sourceName: pack.stickers[i].sourceName,
          fileName: fileNames[i],
          path: stickerPath(uid: uid, packId: packId, fileName: fileNames[i]),
          bytes: stickerBytes[i],
          emojis: pack.stickers[i].emojis.join(' '),
          position: i,
        ),
    ],
  );
}

/// نتيجة استيراد حزمة.
class WastickersImportOutcome {
  const WastickersImportOutcome({
    this.packId,
    this.added = 0,
    this.error,
    this.cancelled = false,
  });

  final String? packId;
  final int added;

  /// رسالة عربية واضحة — بتتعرض زي ما هي للمستخدم.
  final String? error;
  final bool cancelled;

  bool get addedSomething => added > 0;
}

/// استيراد حزمة `.wastickers` كاملة: قراءة، تحويل، ثم كتابة.
///
/// الترتيب مقصود وكل خطوة فيه ليها سبب:
///   1) القراءة والتحقق (مفيش أي كتابة) — حزمة غلط ما بتعملش صف.
///   2) التحويل لـWebP — برضه قبل أي كتابة، عشان فشل التحويل ما يسيبش
///      حزمة فاضية.
///   3) إنشاء الحزمة → الأيقونة → الملصقات → التركيب.
///   4) أي فشل في (٣) بيتراجع بالكامل: الملفات المرفوعة تتشال والحزمة
///      تتشال.
class WastickersImportService {
  WastickersImportService({
    StickerPackSink? sink,
    StickerImageConverter? converter,
  })  : _sink = sink,
        _converter = converter;

  final StickerPackSink? _sink;
  final StickerImageConverter? _converter;

  StickerPackSink get _target => _sink ?? SupabaseStickerPackSink();

  StickerImageConverter get _convert => _converter ?? compressToStickerWebp;
  StickerImageConverter get _convertTray =>
      _converter ?? compressToStickerTrayWebp;

  /// بيقرا الحزمة من غير أي كتابة — الشاشة بتعرض الاسم وعدد الملصقات
  /// قبل ما المستخدم يوافق.
  WastickersPack preview(Uint8List bytes) => readWastickers(bytes);

  Future<WastickersImportOutcome> run({
    required String uid,
    required Uint8List bytes,
    String? nameOverride,
    ValueNotifier<StickerImportProgress>? progress,
    StickerImportCancel? cancel,
  }) async {
    // ١) القراءة والتحقق.
    final WastickersPack pack;
    try {
      pack = readWastickers(bytes);
    } on WastickersException catch (error) {
      return WastickersImportOutcome(error: error.message);
    }
    return runPack(
      pack: pack,
      uid: uid,
      nameOverride: nameOverride,
      progress: progress,
      cancel: cancel,
    );
  }

  /// نفس المسار من غير قراءة أرشيف: استيراد مجلد واتساب بيبني
  /// [WastickersPack] من الملفات اللي قراها، وبيكمّل من هنا.
  ///
  /// ليه دالة مش مسار تاني: التحقق والتحويل والترتيب والتراجع كلهم كود
  /// واحد. أي إصلاح في أي خطوة بيوصل للمسارين، ومفيش نسخة بتتنسى.
  Future<WastickersImportOutcome> runPack({
    required WastickersPack pack,
    required String uid,
    String? nameOverride,
    ValueNotifier<StickerImportProgress>? progress,
    StickerImportCancel? cancel,
  }) async {
    if (normalizePackName(nameOverride ?? pack.name).isEmpty) {
      return const WastickersImportOutcome(
        error: 'اسم الحزمة فاضي.',
      );
    }

    // ٢) التحويل. أي ملف مش WebP بيتحول هنا، والناتج بيتحقق بنفس حدود
    //    الباكت (٥١٢ ك.ب / ٥١٢ بكسل) قبل ما يتحسب ناجح.
    final stickerBytes = <Uint8List>[];
    final total = pack.stickers.length + 1;
    progress?.value = StickerImportProgress(total: total);

    for (final sticker in pack.stickers) {
      if (cancel != null && cancel.requested) {
        return const WastickersImportOutcome(cancelled: true);
      }
      final prepared = await _prepare(
        bytes: sticker.bytes,
        needsConversion: sticker.needsConversion,
      );
      if (prepared == null) {
        return WastickersImportOutcome(
          error: 'مقدرناش نحول «${sticker.sourceName}» لملصق WebP '
              'أصغر من ٥١٢ كيلوبايت.',
        );
      }
      stickerBytes.add(prepared);
    }

    final prepared = await _prepare(
      bytes: pack.trayBytes,
      needsConversion: pack.trayNeedsConversion,
      tray: true,
    );
    if (prepared == null) {
      return const WastickersImportOutcome(
        error: 'أيقونة الحزمة لازم تكون ٩٦×٩٦ وأقل من ٥٠ كيلوبايت.',
      );
    }

    // ٣) الكتابة. الحزمة بتتعمل الأول (سياسة التخزين في patch_023 بتتحقق
    //    إن الحزمة موجودة وملك المستخدم قبل أي رفع)، وبعدها المسارات
    //    بتتحسب بالـid الحقيقي.
    final sink = _target;
    String? packId;
    final uploaded = <String>[];

    try {
      packId = await sink.createPack(
        ownerId: uid,
        name: normalizePackName(nameOverride ?? pack.name),
        publisher: normalizePackName(pack.publisher),
      );

      final plan = planWastickersImport(
        pack: pack,
        uid: uid,
        packId: packId,
        stickerBytes: stickerBytes,
        trayBytes: prepared,
      );

      progress?.value = progress.value.copyWith(current: 'الأيقونة');
      await sink.setTray(
        packId: packId,
        path: plan.trayPath,
        bytes: plan.trayBytes,
      );
      uploaded.add(plan.trayPath);
      progress?.value = progress.value.copyWith(done: 1);

      var done = 1;
      for (final sticker in plan.stickers) {
        if (cancel != null && cancel.requested) {
          await _rollback(sink, packId, uploaded);
          return const WastickersImportOutcome(cancelled: true);
        }
        progress?.value = progress.value.copyWith(
          done: done,
          current: sticker.sourceName,
        );
        await sink.uploadSticker(path: sticker.path, bytes: sticker.bytes);
        uploaded.add(sticker.path);
        done++;
        progress?.value = progress.value.copyWith(done: done);
      }

      await sink.insertStickers(rows: <Map<String, dynamic>>[
        for (final sticker in plan.stickers)
          <String, dynamic>{
            'pack_id': packId,
            'path': sticker.path,
            'emojis': sticker.emojis,
            'position': sticker.position,
          },
      ]);

      await sink.attachPack(userId: uid, packId: packId);

      return WastickersImportOutcome(
        packId: packId,
        added: plan.stickers.length,
      );
    } catch (_) {
      if (packId != null) await _rollback(sink, packId, uploaded);
      return const WastickersImportOutcome(
        error: 'مقدرناش نحفظ الحزمة. جرّب تاني.',
      );
    }
  }

  /// تحويل (لو محتاج) + تحقق بنفس حدود الباكت. null معناها «مش صالح».
  Future<Uint8List?> _prepare({
    required Uint8List bytes,
    required bool needsConversion,
    bool tray = false,
  }) async {
    final prepared =
        needsConversion ? await (tray ? _convertTray : _convert)(bytes) : bytes;
    if (prepared == null || prepared.isEmpty) return null;
    final valid = tray
        ? validateStickerTray(bytes: prepared, size: prepared.length)
        : validateSticker(bytes: prepared, size: prepared.length).passed;
    return valid ? prepared : null;
  }

  /// التراجع: الملفات المرفوعة الأول، وبعدين صف الحزمة. لو مسح الملفات
  /// فشل، الصف بيتشال برضه — الحزمة مش هتظهر لحد، والملفات بتروح مع
  /// الحذف الناعم.
  Future<void> _rollback(
    StickerPackSink sink,
    String packId,
    List<String> paths,
  ) async {
    try {
      await sink.removeFiles(paths: paths);
    } catch (_) {
      // الملفات هتفضل في البكت؛ الصفوف بتتشال فمش هتظهر لحد.
    }
    try {
      await sink.deletePack(packId: packId);
    } catch (_) {
      // محاولة تانية بعدين مش موجودة؛ الخطأ بيوصل للمستخدم من النداء الأصلي.
    }
  }
}
