import 'dart:async';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../sticker_import_service.dart';
import '../sticker_store.dart';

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

  /// حد البكت نفسه (`file_size_limit` في patch_023). الرفع فوقه بيترفض
  /// من التخزين برسالة مش واضحة، فبنقوله للمستخدم بنفسنا.
  static const int maxFileBytes = 524288;

  static const String _packKeyPrefix = 'local_sticker_server_pack_v1';
  static const String _pathKeyPrefix = 'local_sticker_server_path_v1';
  static const String _positionKeyPrefix = 'local_sticker_server_pos_v1';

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
    final localPath = sticker.localFilePath;
    if (localPath == null || localPath.isEmpty) return null;
    // تاب «الأخيرة» بيحفظ المسار بس، فلو المفتاح مش موجود بنستخرجه من شكل
    // المسار: <filesDir>/stickers/<packKey>/<file>.webp.
    final segments = localPath.split('/');
    final packKey = sticker.localPackKey ??
        (segments.length >= 2 ? segments[segments.length - 2] : null);
    if (packKey == null || packKey.isEmpty) return null;

    final db = _db;
    if (db == null) return null;
    final uid = db.auth.currentUser?.id;
    if (uid == null) return null;

    final fileName = localPath.split('/').last;
    if (fileName.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final pathKey = '$_pathKeyPrefix:$packKey/$fileName';
    final packKeyPref = '$_packKeyPrefix:$packKey';
    final cachedPath = prefs.getString(pathKey);
    final cachedPack = prefs.getString(packKeyPref);
    if (cachedPath != null && cachedPack != null) {
      return (path: cachedPath, packId: cachedPack);
    }

    final file = File(localPath);
    try {
      if (!await file.exists()) return null;
      if (await file.length() > maxFileBytes) return null;
    } catch (_) {
      return null;
    }

    try {
      final packId = cachedPack ??
          await _ensureServerPack(
            db: db,
            uid: uid,
            packKey: packKey,
            name: sticker.localPackName ?? 'ملصقات',
          );
      if (packId == null) return null;
      if (cachedPack == null) await prefs.setString(packKeyPref, packId);

      final path = '$uid/$packId/$fileName';
      await db.storage.from(StickerImportService.bucket).upload(
            path,
            file,
            fileOptions: const FileOptions(
              contentType: 'image/webp',
              upsert: true,
            ),
          );
      await prefs.setString(pathKey, path);
      // الصف في جدول الملصقات مش لازم للإرسال (الرسالة شايلة المسار)،
      // بس بيسيب الحزمة ظاهرة للمستخدم على أجهزته التانية.
      unawaited(_insertStickerRow(db, packId, path, sticker.emojis, prefs));
      return (path: path, packId: packId);
    } catch (_) {
      return null;
    }
  }

  Future<String?> _ensureServerPack({
    required SupabaseClient db,
    required String uid,
    required String packKey,
    required String name,
  }) async {
    try {
      final row = await db
          .from('sticker_packs')
          .insert(<String, dynamic>{
            'owner_id': uid,
            'name': _clampName(name),
          })
          .select('id')
          .single();
      final packId = row['id'] as String?;
      if (packId == null) return null;
      try {
        await db.from('user_sticker_packs').insert(<String, dynamic>{
          'user_id': uid,
          'pack_id': packId,
        });
      } catch (_) {
        // مركّبة أصلًا أو النداء فشل: الحزمة اتعملت، والملصق هيرتفع.
      }
      return packId;
    } catch (_) {
      return null;
    }
  }

  Future<void> _insertStickerRow(
    SupabaseClient db,
    String packId,
    String path,
    String emojis,
    SharedPreferences prefs,
  ) async {
    try {
      final key = '$_positionKeyPrefix:$packId';
      final next = (prefs.getInt(key) ?? 0) + 1;
      await prefs.setInt(key, next);
      await db.from('stickers').insert(<String, dynamic>{
        'pack_id': packId,
        'path': path,
        'emojis': emojis,
        'position': next,
      });
    } catch (_) {
      // الصف مش شرط للإرسال، والمسار نفسه مرفوع خلاص.
    }
  }

  /// اسم الحزمة على السيرفر محدود بـ٦٠ حرف (constraint في patch_023).
  String _clampName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'ملصقات';
    return trimmed.length <= 60 ? trimmed : trimmed.substring(0, 60);
  }
}
