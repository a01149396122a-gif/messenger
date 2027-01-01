import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../offline_error.dart';
import '../sticker_import.dart' show stickerMaxBytes, validateSticker;
import '../sticker_import_service.dart';
import '../sticker_store.dart';

class LocalStickerUploadException implements Exception {
  const LocalStickerUploadException(this.message);

  final String message;
}

/// رفع ملصق مستورد لسيرفر رسايل وقت إرساله أول مرة.
///
/// الملصقات المستوردة من تطبيقات الملصقات محفوظة على الجهاز بس. عشان
/// تتبعت في محادثة، لازم يبقى ليها مسار في التخزين: بنعمل حزمة للمستخدم
/// مرة واحدة، ونرفع الملف تحت `<uid>/<pack_id>/<file>` (نفس شكل
/// الاستيراد العادي، عشان المستقبل يقراه بنفس الكود).
///
/// المسار بيتخزن في الجهاز، فأول رفع بس هو اللي بيكلّم الشبكة.
class LocalStickerUpload {
  LocalStickerUpload({SupabaseClient? client}) : _client = client;

  static final LocalStickerUpload instance = LocalStickerUpload();

  /// نفس حد واتساب Help Center، 2026-12-29، مصدره sticker_import.dart.

  static const String _packKeyPrefix = 'local_sticker_server_pack_v1';
  static const String _pathKeyPrefix = 'local_sticker_server_path_v1';
  static const String _positionKeyPrefix = 'local_sticker_server_pos_v1';

  @visibleForTesting
  static ({String path, String pack}) cacheKeysFor({
    required String userId,
    required String packKey,
    required String fileName,
  }) =>
      (
        path: '$_pathKeyPrefix:$userId:$packKey/$fileName',
        pack: '$_packKeyPrefix:$userId:$packKey',
      );

  final SupabaseClient? _client;

  SupabaseClient? get _db {
    final injected = _client;
    if (injected != null) return injected;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  /// المسار على السيرفر والحزمة اللي اترفع تحتها، أو null لو مش ممكن
  /// (مش مسجل دخول، الملف مش موجود، أو أكبر من حد التخزين).
  Future<({String path, String packId})?> ensureUploaded(
    StickerItem sticker,
  ) async {
    final localPath = sticker.localFilePath?.isNotEmpty == true
        ? sticker.localFilePath!
        : (sticker.isLocalFile ? sticker.path : null);
    if (localPath == null || localPath.isEmpty) return null;
    // تاب «الأخيرة» بيحفظ المسار بس، فلو المفتاح مش موجود بنستخرجه من شكل
    // المسار: <filesDir>/stickers/<packKey>/<file>.webp.
    final segments = localPath.split('/');
    final packKey = sticker.localPackKey ??
        (segments.length >= 2 ? segments[segments.length - 2] : null);
    if (packKey == null || packKey.isEmpty) {
      throw const LocalStickerUploadException('مش قادر أتعرف على حزمة الملصق.');
    }

    final db = _db;
    if (db == null) {
      throw const LocalStickerUploadException('سجّل دخولك عشان تبعت الملصق.');
    }
    final uid = db.auth.currentUser?.id;
    if (uid == null) {
      throw const LocalStickerUploadException('سجّل دخولك عشان تبعت الملصق.');
    }

    final fileName = localPath.split('/').last;
    if (fileName.isEmpty) {
      throw const LocalStickerUploadException('اسم ملف الملصق مش صالح.');
    }
    final String safeName = fileName
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll('..', '_');
    final String webpName = safeName.toLowerCase().endsWith('.webp')
        ? '${safeName.substring(0, safeName.length - 5)}.webp'
        : '$safeName.webp';
    final String serverFileName =
        webpName == '.webp' ? 'sticker.webp' : webpName;

    final prefs = await SharedPreferences.getInstance();
    final keys = cacheKeysFor(
      userId: uid,
      packKey: packKey,
      fileName: fileName,
    );
    final pathKey = keys.path;
    final packKeyPref = keys.pack;
    final cachedPath = prefs.getString(pathKey);
    final cachedPack = prefs.getString(packKeyPref);
    if (cachedPath != null && cachedPack != null) {
      return (path: cachedPath, packId: cachedPack);
    }

    final file = File(localPath);
    final Uint8List bytes;
    try {
      if (!await file.exists()) {
        throw const LocalStickerUploadException('الملصق مش موجود على الجهاز.');
      }
      if (await file.length() > stickerMaxBytes) {
        throw const LocalStickerUploadException(
          'الملصق لازم يكون ٥١٢×٥١٢ وأقل من ١٠٠ كيلوبايت.',
        );
      }
      bytes = await file.readAsBytes();
      if (bytes.length > stickerMaxBytes ||
          !validateSticker(bytes: bytes, size: bytes.length).passed) {
        throw const LocalStickerUploadException(
          'الملصق لازم يكون ٥١٢×٥١٢ وأقل من ١٠٠ كيلوبايت.',
        );
      }
    } on LocalStickerUploadException {
      rethrow;
    } catch (_) {
      throw const LocalStickerUploadException('مش قادر أقرأ ملف الملصق.');
    }

    try {
      final packId = cachedPack ??
          await _ensureServerPack(
            db: db,
            uid: uid,
            packKey: packKey,
            name: sticker.localPackName ?? 'ملصقات',
          );
      if (packId == null) {
        throw const LocalStickerUploadException('مش قادر أجهّز حزمة الملصق.');
      }
      if (cachedPack == null) await prefs.setString(packKeyPref, packId);

      final path =
          '$uid/$packId/${DateTime.now().microsecondsSinceEpoch}_$serverFileName';
      await db.storage.from(StickerImportService.bucket).uploadBinary(
            path,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'image/webp',
              upsert: false,
            ),
          );
      await prefs.setString(pathKey, path);
      // الصف في جدول الملصقات مش لازم للإرسال (الرسالة شايلة المسار)،
      // بس بيسيب الحزمة ظاهرة للمستخدم على أجهزته التانية.
      unawaited(_insertStickerRow(db, packId, path, sticker.emojis, prefs));
      return (path: path, packId: packId);
    } catch (error) {
      if (error is LocalStickerUploadException) rethrow;
      throw const LocalStickerUploadException(
        'مش قادر أرفع الملصق دلوقتي. جرّب تاني لما النت يستقر.',
      );
    }
  }

  Future<String?> _ensureServerPack({
    required SupabaseClient db,
    required String uid,
    required String packKey,
    required String name,
  }) async {
    late final Map<String, dynamic> row;
    try {
      row = await db
          .from('sticker_packs')
          .insert(<String, dynamic>{
            'owner_id': uid,
            'name': _clampName(name),
          })
          .select('id')
          .single();
    } catch (error) {
      throw LocalStickerUploadException(
        _packSetupFailureMessage(error, 'إنشاء حزمة الملصق'),
      );
    }

    final Object? id = row['id'];
    if (id is! String || id.isEmpty) {
      throw const LocalStickerUploadException(
        'الخادم لم يُرجع معرّف حزمة الملصق، فلم يبدأ رفعه.',
      );
    }
    final String packId = id;

    try {
      await db.from('user_sticker_packs').upsert(
        <String, dynamic>{'user_id': uid, 'pack_id': packId},
        onConflict: 'user_id,pack_id',
        ignoreDuplicates: true,
      );
    } catch (error) {
      throw LocalStickerUploadException(
        _packSetupFailureMessage(error, 'ربط الحزمة بحسابك'),
      );
    }
    return packId;
  }

  String _packSetupFailureMessage(Object error, String action) {
    if (isOfflineError(error)) {
      return 'الاتصال بالخادم انقطع أثناء $action. تحقق من الإنترنت ثم أعد المحاولة.';
    }
    if (error is PostgrestException &&
        (error.code == '42501' || error.code == 'PGRST301')) {
      return 'الخادم رفض $action بسبب صلاحيات الحساب. سجّل الدخول مجددًا أو تحقق من صلاحياتك.';
    }
    return 'تعذر $action على الخادم؛ لم يبدأ رفع الملصق. حاول مرة أخرى.';
  }

  Future<void> _insertStickerRow(
    SupabaseClient db,
    String packId,
    String path,
    String emojis,
    SharedPreferences prefs,
  ) async {
    final key = '$_positionKeyPrefix:$packId';
    try {
      // بعد حذف آخر عنصر أو إعادة تثبيت التطبيق ممكن يبقى عدّاد prefs
      // قديمًا. خُد أعلى موضع من السيرفر عشان ما نعيدش استخدام موضع موجود.
      final rows = await db
          .from('stickers')
          .select('position')
          .eq('pack_id', packId)
          .order('position', ascending: false)
          .limit(1);
      final int latest = rows.isNotEmpty
          ? (rows.first['position'] as num?)?.toInt() ?? -1
          : -1;
      final int next = math.max(prefs.getInt(key) ?? 0, latest + 1).toInt();
      await db.from('stickers').insert(<String, dynamic>{
        'pack_id': packId,
        'path': path,
        'emojis': emojis,
        'position': next,
      });
      await prefs.setInt(key, next + 1);
    } catch (_) {
      // فشل تسجيل الصف ما يمنعش إرسال الملصق؛ بس ما نخزّنش موضع محلي
      // تخميني يقدر يعمل تكرار في الرفع الجاي.
    }
  }

  /// اسم الحزمة على السيرفر محدود بـ٦٠ حرف (constraint في patch_023).
  String _clampName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'ملصقات';
    return trimmed.length <= 60 ? trimmed : trimmed.substring(0, 60);
  }
}
