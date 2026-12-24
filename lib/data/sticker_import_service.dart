import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'sticker_import.dart';

/// ملف مرشّح للاستيراد من الموبايل.
class StickerCandidate {
  const StickerCandidate({
    required this.name,
    required this.file,
    required this.size,
  });

  /// الاسم زي ما هو على الجهاز (ممكن يكون عربي أو فيه مسافات).
  final String name;
  final File file;
  final int size;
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

/// الكتابة على مؤشر التقدّم.
///
/// المؤشر ملك الحوار اللي فتح الاستيراد، والحوار ممكن يتقفل قبل ما الاستيراد
/// يخلص (زر رجوع، أو الشاشة كلها اتقفلت). الكتابة على ValueNotifier متمسوح
/// بترمي، والاستثناء ده كان بيوقف الاستيراد في نصه والنتيجة تضيع. هنا بنكتب
/// بأمان: لو المؤشر مات، الاستيراد بيكمّل ومحدش بيتفرج بس.
void _writeProgress(
  ValueNotifier<StickerImportProgress>? progress,
  StickerImportProgress Function(StickerImportProgress current) update,
) {
  if (progress == null) return;
  try {
    progress.value = update(progress.value);
  } catch (_) {
    // المؤشر متمسوح: مفيش حاجة نعملها.
  }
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
      final result = await FilePicker.platform.pickFiles(
        allowMultiple: true,
        withData: false,
        type: FileType.any,
      );
      final files = result?.files;
      if (files == null || files.isEmpty) return null;
      final out = <StickerCandidate>[];
      for (final picked in files) {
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
      return const StickerImportResult(error: 'اسم الحزمة فاضي.');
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
      final head = await _readHead(candidate.file);
      if (head == null) {
        reject(StickerRejectReason.unreadable);
        continue;
      }
      final info = parseWebpHeader(head.bytes);
      if (info == null) {
        reject(head.bytes.isEmpty
            ? StickerRejectReason.empty
            : StickerRejectReason.notWebp);
        continue;
      }
      // الحجم من الملف نفسه مش من اللي المنتقي قاله: هو اللي هيروح
      // للسيرفر، وهو اللي الباكت بيرفضه لو عدّى 512 ك.ب.
      if (head.length > stickerMaxBytes) {
        reject(StickerRejectReason.tooLarge);
        continue;
      }
      if (info.width > stickerMaxSide || info.height > stickerMaxSide) {
        reject(StickerRejectReason.tooBig);
        continue;
      }
      valid.add(_ValidSticker(candidate: candidate));
    }

    if (valid.isEmpty) {
      final rejected = reasons.values.fold<int>(0, (a, b) => a + b);
      _writeProgress(
        progress,
        (_) => StickerImportProgress(rejected: rejected),
      );
      return StickerImportResult(rejected: rejected, reasons: reasons);
    }

    // ٢) الترتيب بالاسم (natural sort) — هو ترتيب الملصقات في الشيت.
    valid.sort((a, b) => naturalCompare(a.candidate.name, b.candidate.name));
    final fileNames = stickerFileNames(valid.map((v) => v.candidate.name));

    _writeProgress(progress, (_) => StickerImportProgress(total: valid.length));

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
        error: 'مقدرناش نعمل الحزمة. جرّب تاني.',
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
      _writeProgress(
        progress,
        (current) => current.copyWith(
          total: valid.length,
          done: done,
          current: item.candidate.name,
        ),
      );
      try {
        await db.storage.from(bucket).upload(
              path,
              item.candidate.file,
              fileOptions: const FileOptions(
                contentType: 'image/webp',
                upsert: false,
              ),
            );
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
      _writeProgress(
        progress,
        (current) => current.copyWith(
          total: valid.length,
          done: done,
          current: item.candidate.name,
        ),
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
      // الصف موجود أصلًا (نفس الباكت اتستورد قبل كده) مش خطأ. أي سبب تاني
      // معناه إن الباكت وملصقاته موجودين بس مش هيظهروا في شيت الملصقات —
      // كان الـcatch الفاضي بيرجّع نجاح على حزمة المستخدم مش شايفها.
      final linked = await _isPackLinked(db, uid: uid, packId: packId);
      if (linked == false) {
        // مفيش ربط ومفيش ظهور: بنرجّع اللي اترفع زي ما كان بدل ما نسيب
        // حزمة يتيمة المستخدم مش شايفها ومش عارف يعيد استيرادها.
        await _rollback(db, packId, uploadedPaths);
        return StickerImportResult(
          rejected: reasons.values.fold<int>(0, (a, b) => a + b),
          reasons: reasons,
          error: 'الملصقات اترفعت بس مش اتضافت لملصقاتك. جرّب تاني.',
        );
      }
      if (linked == null) {
        // مقدرناش نتأكد (الشبكة قطعت وسط الفحص): مفيش مسح عشان ما نضيّعش
        // شغل مرفوع، والمستخدم بيعرف إن النتيجة مش مؤكدة.
        return StickerImportResult(
          packId: packId,
          added: rows.length,
          rejected: reasons.values.fold<int>(0, (a, b) => a + b),
          reasons: reasons,
          error: 'الملصقات اترفعت، بس مقدرناش نتأكد إنها ظهرت في شيت '
              'الملصقات. افتح الشيت وشوف.',
        );
      }
    }

    return StickerImportResult(
      packId: packId,
      added: rows.length,
      rejected: reasons.values.fold<int>(0, (a, b) => a + b),
      reasons: reasons,
    );
  }

  /// هل الحزمة مربوطة بالمستخدم؟ `null` = الفحص نفسه فشل (مفيش نت مثلًا)،
  /// وده مش زي «مش مربوطة».
  Future<bool?> _isPackLinked(
    SupabaseClient db, {
    required String uid,
    required String packId,
  }) async {
    try {
      final row = await db
          .from('user_sticker_packs')
          .select('pack_id')
          .eq('user_id', uid)
          .eq('pack_id', packId)
          .maybeSingle();
      return row != null;
    } catch (_) {
      return null;
    }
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
  Future<_FileHead?> _readHead(File file) async {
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
