import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'sticker_import.dart';

/// ملف مرشّح للاستيراد.
///
/// على الموبايل/الديسكتوب بنقرا من مسار الملف ([file])، وعلى الويب مفيش
/// مسارات أصلاً: منتقي المتصفح بيرجّع البايتات ([bytes]) بس. الحقلين
/// واحد منهم بس بيكون موجود، والخدمة بتتعامل مع الاتنين بنفس القواعد.
class StickerCandidate {
  const StickerCandidate({
    required this.name,
    required this.size,
    this.file,
    this.bytes,
  });

  /// الاسم زي ما هو على الجهاز (ممكن يكون عربي أو فيه مسافات).
  final String name;
  final int size;

  /// ملف على القرص — null على الويب.
  final File? file;

  /// بايتات الملف — بتتملا على الويب بس.
  final Uint8List? bytes;

  bool get hasBytes => bytes != null && bytes!.isNotEmpty;
}

/// حالة الاستيراد اللي شريط التقدم بيقرا منها.
class StickerImportProgress {
  const StickerImportProgress({
    this.total = 0,
    this.done = 0,
    this.rejected = 0,
    this.current = '',
  });

  /// عدد الملفات اللي عدّت التحقق وهتترفع.
  final int total;
  final int done;
  final int rejected;
  final String current;

  double get fraction {
    if (total <= 0) return 0;
    final value = done / total;
    return value < 0 ? 0 : (value > 1 ? 1 : value);
  }

  StickerImportProgress copyWith({
    int? total,
    int? done,
    int? rejected,
    String? current,
  }) =>
      StickerImportProgress(
        total: total ?? this.total,
        done: done ?? this.done,
        rejected: rejected ?? this.rejected,
        current: current ?? this.current,
      );
}

/// زرار الإلغاء بيكتب هنا، والاستيراد بيقف عند أول ملف بعده.
class StickerImportCancel {
  bool _requested = false;

  bool get requested => _requested;

  void request() => _requested = true;
}

/// نتيجة الاستيراد: اللي اتضاف، واللي اترفض مقسوم على السبب.
class StickerImportResult {
  const StickerImportResult({
    this.packId,
    this.added = 0,
    this.rejected = 0,
    this.reasons = const <StickerRejectReason, int>{},
    this.cancelled = false,
    this.error,
  });

  final String? packId;
  final int added;
  final int rejected;
  final Map<StickerRejectReason, int> reasons;
  final bool cancelled;
  final String? error;

  bool get addedSomething => added > 0;

  String get summary =>
      importSummary(added: added, rejected: rejected, reasons: reasons);
}

/// استيراد ملصقات من الموبايل إلى باكت شخصي.
///
/// القواعد اللي الكود ده مبني عليها:
///   * الملف بيتحفظ **زي ما هو**. مفيش إعادة ترميز ولا تصغير: التحقق
///     بيقرا أول 30 بايت بس (هيدر WebP) والحجم، والبايتات بتروح للتخزين
///     كما هي.
///   * المسار هو هوية الملصق: `<uid>/<pack_id>/<file>.webp` — عمق مجلدين
///     وأول مجلد هو المستخدم، وده اللي سياسة `stickers` في patch_023
///     بتتحقق منه.
///   * الباكت شخصي: صف في `sticker_packs` بملكية المستخدم + صف في
///     `user_sticker_packs` لصاحبه بس. مفيش أي نشر في قوائم عامة.
class StickerImportService {
  StickerImportService({SupabaseClient? client}) : _client = client;

  /// مش بنلمس Supabase.instance في الباني — نفس سبب StickerStore:
  /// الاختبارات بتبني الشاشة من غير تهيئة.
  final SupabaseClient? _client;

  static const String bucket = 'stickers';

  SupabaseClient? get _db {
    final injected = _client;
    if (injected != null) return injected;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------
  // الاختيار
  // ------------------------------------------------------------

  /// بيجرّب مجلد الأول (لو النظام ساند)، ولو رجع فاضي أو مقروءش،
  /// المستخدم بيختار ملفات بنفسه.
  ///
  /// بيرجع null لو المستخدم قفل الاختيار من غير ما ياخد حاجة.
  Future<List<StickerCandidate>?> pickCandidates() async {
    final fromFolder = await _pickFolder();
    if (fromFolder != null && fromFolder.isNotEmpty) return fromFolder;
    return _pickFiles();
  }

  Future<List<StickerCandidate>?> _pickFolder() async {
    // منتقي المجلدات مش موجود في المتصفح، ومحاولته بترمي استثناء.
    if (kIsWeb) return null;
    try {
      final path = await FilePicker.platform.getDirectoryPath();
      if (path == null || path.isEmpty) return null;
      final directory = Directory(path);
      if (!await directory.exists()) return null;
      final out = <StickerCandidate>[];
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.isEmpty
            ? entity.path.split('/').last
            : entity.uri.pathSegments.last;
        if (name.startsWith('.')) continue;
        int size;
        try {
          size = await entity.length();
        } catch (_) {
          size = 0;
        }
        out.add(StickerCandidate(name: name, file: entity, size: size));
      }
      return out;
    } catch (_) {
      // أندرويد 11+: مسار الـ SAF مش دايماً مقروء كملف عادي — بنرجع
      // لاختيار الملفات بدل ما نقف.
      return null;
    }
  }

  Future<List<StickerCandidate>?> _pickFiles() async {
    try {
      // FileType.any مقصود: التحقق من النوع بيحصل بالبصمة (RIFF/WEBP)
      // مش بالامتداد، فمفيش سبب نخفي ملفات المستخدم بسبب اسمها.
      // on web withData بيجيب البايتات مع الاختيار، لأن المتصفح مش بيسمح
      // للتطبيق يفتح مسار الملف بنفسه.
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: kIsWeb,
        type: FileType.any,
      );
      final files = result?.files;
      if (files == null || files.isEmpty) return null;
      final out = <StickerCandidate>[];
      for (final picked in files) {
        final bytes = picked.bytes;
        if (kIsWeb) {
          if (bytes == null || bytes.isEmpty) continue;
          out.add(StickerCandidate(
            name: picked.name,
            bytes: bytes,
            size: bytes.length,
          ));
          continue;
        }
        final path = picked.path;
        if (path == null || path.isEmpty) continue;
        out.add(StickerCandidate(
          name: picked.name,
          file: File(path),
          size: picked.size,
        ));
      }
      return out;
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------
  // الاستيراد
  // ------------------------------------------------------------

  Future<StickerImportResult> run({
    required String uid,
    required String packName,
    required List<StickerCandidate> candidates,
    ValueNotifier<StickerImportProgress>? progress,
    StickerImportCancel? cancel,
  }) async {
    final db = _db;
    if (db == null) {
      return const StickerImportResult(
        error: 'مفيش اتصال بالسيرفر. جرّب تاني.',
      );
    }
    final name = normalizePackName(packName);
    if (name.isEmpty) {
      return const StickerImportResult(error: 'اسم الباكت فاضي.');
    }
    // حماية تانية بعد الشاشة: الشاشة بتوقف قبل كده، ولو الكود اتنادى من
    // مكان تاني الحد لسه بيتطبّق.
    final tooMany = packSizeError(candidates.length);
    if (tooMany != null) {
      return StickerImportResult(error: tooMany);
    }

    final reasons = <StickerRejectReason, int>{};
    void reject(StickerRejectReason reason) {
      reasons[reason] = (reasons[reason] ?? 0) + 1;
    }

    // ١) التحقق قبل أي رفع.
    final valid = <_ValidSticker>[];
    for (final candidate in candidates) {
      final check = await checkCandidate(candidate);
      if (check == null) {
        reject(StickerRejectReason.unreadable);
        continue;
      }
      if (!check.passed) {
        reject(check.reason!);
        continue;
      }
      valid.add(_ValidSticker(candidate: candidate));
    }

    if (valid.isEmpty) {
      final rejected = reasons.values.fold<int>(0, (a, b) => a + b);
      progress?.value = StickerImportProgress(rejected: rejected);
      return StickerImportResult(rejected: rejected, reasons: reasons);
    }

    // ٢) الترتيب بالاسم (natural sort) — هو ترتيب الملصقات في الشيت.
    valid.sort((a, b) => naturalCompare(a.candidate.name, b.candidate.name));
    final fileNames = stickerFileNames(valid.map((v) => v.candidate.name));

    progress?.value = StickerImportProgress(total: valid.length);

    // ٣) صف الباكت الأول: سياسة التخزين بتتحقق إن الباكت موجود وملك
    //    المستخدم قبل ما تسمح بأي رفع.
    String packId;
    try {
      final row = await db
          .from('sticker_packs')
          .insert(<String, dynamic>{'owner_id': uid, 'name': name})
          .select('id')
          .single();
      packId = row['id'] as String;
    } catch (_) {
      return StickerImportResult(
        rejected: reasons.values.fold<int>(0, (a, b) => a + b),
        reasons: reasons,
        error: 'مقدرناش نعمل الباكت. جرّب تاني.',
      );
    }

    // ٤) الرفع واحد ورا التاني، بمسار ثابت، من غير إعادة ترميز.
    final uploadedPaths = <String>[];
    final rows = <Map<String, dynamic>>[];
    var done = 0;
    var cancelled = false;

    for (var i = 0; i < valid.length; i++) {
      if (cancel != null && cancel.requested) {
        cancelled = true;
        break;
      }
      final item = valid[i];
      final fileName = fileNames[i];
      final path = stickerPath(uid: uid, packId: packId, fileName: fileName);
      progress?.value = progress.value.copyWith(
        total: valid.length,
        done: done,
        current: item.candidate.name,
      );
      try {
        const options = FileOptions(
          contentType: 'image/webp',
          upsert: false,
        );
        final bytes = item.candidate.bytes;
        if (bytes != null) {
          // الويب: بنرفع البايتات اللي المنتقي رجّعها زي ما هي.
          await db.storage
              .from(bucket)
              .uploadBinary(path, bytes, fileOptions: options);
        } else {
          await db.storage.from(bucket).upload(
                path,
                item.candidate.file!,
                fileOptions: options,
              );
        }
        uploadedPaths.add(path);
        rows.add(<String, dynamic>{
          'pack_id': packId,
          'path': path,
          'emojis': '',
          'position': rows.length,
        });
        done++;
      } catch (_) {
        reject(StickerRejectReason.uploadFailed);
      }
      progress?.value = progress.value.copyWith(
        total: valid.length,
        done: done,
        current: item.candidate.name,
      );
    }

    // ٥) الإلغاء بيرجّع كل حاجة زي ما كانت: الملفات المرفوعة والباكت.
    if (cancelled) {
      await _rollback(db, packId, uploadedPaths);
      return StickerImportResult(
        rejected: reasons.values.fold<int>(0, (a, b) => a + b),
        reasons: reasons,
        cancelled: true,
      );
    }

    if (rows.isEmpty) {
      await _rollback(db, packId, uploadedPaths);
      return StickerImportResult(
        rejected: reasons.values.fold<int>(0, (a, b) => a + b),
        reasons: reasons,
        error: 'مفيش ملف اترفع. جرّب تاني.',
      );
    }

    // ٦) صفوف الملصقات.
    try {
      await db.from('stickers').insert(rows);
    } catch (_) {
      await _rollback(db, packId, uploadedPaths);
      return StickerImportResult(
        rejected: reasons.values.fold<int>(0, (a, b) => a + b),
        reasons: reasons,
        error: 'الملصقات اترفعت بس مش اتسجلت. جرّب تاني.',
      );
    }

    // ٧) الباكت شخصي: صف التركيب لصاحبه بس، عشان يظهر في شيت الملصقات.
    try {
      await db.from('user_sticker_packs').insert(<String, dynamic>{
        'user_id': uid,
        'pack_id': packId,
      });
    } catch (_) {
      // لو الصف موجود أصلاً (تكرار) مش مشكلة؛ الباكت موجود وملصقاته.
    }

    return StickerImportResult(
      packId: packId,
      added: rows.length,
      rejected: reasons.values.fold<int>(0, (a, b) => a + b),
      reasons: reasons,
    );
  }

  /// بيمسح اللي اترفع والباكت — عشان الإلغاء ما يسيبش نص باكت.
  Future<void> _rollback(
    SupabaseClient db,
    String packId,
    List<String> paths,
  ) async {
    if (paths.isNotEmpty) {
      try {
        await db.storage.from(bucket).remove(paths);
      } catch (_) {
        // الملفات هتفضل في البكت؛ الصفوف بتتشال فمش هتظهر لحد.
      }
    }
    try {
      await db.from('sticker_packs').delete().eq('id', packId);
    } catch (_) {
      // نفس الحكاية: الصف بيتشال تاني في المحاولة الجاية.
    }
  }

  /// أول 30 بايت بس — كل اللي هيدر WebP محتاجه، وأي ملف كبير مش
  /// هيتقرا في الذاكرة كلها. ومعاهم الطول الحقيقي من الملف.
  /// تحقق من مرشح واحد قبل الرفع — بايتات (ويب) أو ملف (موبايل).
  ///
  /// بيرجع null لو الملف مش مقروء أصلاً؛ غير كده نتيجة التحقق النقي
  /// اللي في `sticker_import.dart` (بصمة، حجم، أبعاد).
  static Future<StickerValidation?> checkCandidate(
    StickerCandidate candidate,
  ) async {
    final head = await _readHead(candidate);
    if (head == null) return null;
    return validateSticker(bytes: head.bytes, size: head.length);
  }

  static Future<_FileHead?> _readHead(StickerCandidate candidate) async {
    // الويب: البايتات موجودة في الذاكرة أصلاً، مفيش ملف نفتحه.
    final raw = candidate.bytes;
    if (raw != null) {
      if (raw.isEmpty) return _FileHead(length: 0, bytes: Uint8List(0));
      final take = raw.length < 30 ? raw.length : 30;
      return _FileHead(
        length: raw.length,
        bytes: Uint8List.sublistView(raw, 0, take),
      );
    }
    final file = candidate.file;
    if (file == null) return null;
    RandomAccessFile? handle;
    try {
      handle = await file.open();
      final length = await handle.length();
      if (length <= 0) return _FileHead(length: 0, bytes: Uint8List(0));
      final take = length < 30 ? length : 30;
      final bytes = await handle.read(take);
      return _FileHead(length: length, bytes: Uint8List.fromList(bytes));
    } catch (_) {
      return null;
    } finally {
      try {
        await handle?.close();
      } catch (_) {
        // مقفول خلاص
      }
    }
  }
}

class _FileHead {
  _FileHead({required this.length, required this.bytes});

  final int length;
  final Uint8List bytes;
}

class _ValidSticker {
  _ValidSticker({required this.candidate});

  final StickerCandidate candidate;
}
