import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

/// العمليات اللي استيراد حزمة محتاجها من السيرفر، كواجهة صغيرة.
///
/// ليه واجهة مش نداءات مباشرة: الاستيراد كله (ترتيب، عدّ، تراجع) بيتختبر
/// في `flutter test` من غير سيرفر ولا شبكة. النداءات الحقيقية كلها في
/// [SupabaseStickerPackSink]، والاختبارات بتحط بديل بيسجّل النداءات.
///
/// نفس الجداول اللي patch_023 عملها: `sticker_packs` (المالك في
/// `owner_id`)، `stickers` (الترتيب في `position`)، `user_sticker_packs`
/// (المستخدم في `user_id`).
abstract class StickerPackSink {
  /// بينشئ صف الحزمة وبيرجّع الـid.
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  });

  /// بيرفع أيقونة الحزمة وبيحط مسارها في `sticker_packs.tray_path`.
  Future<void> setTray({
    required String packId,
    required String path,
    required Uint8List bytes,
  });

  /// بيرفع ملف ملصق واحد على مساره.
  ///
  /// [contentType] بيتحدد من صيغة الملف اللي بنرفعه: ملصقات الاستيراد
  /// webp، وملصق «إنشاء ملصق» من صورة المستخدم png — التطبيق مفيهوش
  /// مُرمِّز WebP، وشيت الملصقات بيقرا الملف من اللينك مش من نوع المحتوى،
  /// فالاتنين بيتعرضوا زي بعض.
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  });

  /// بيكتب صفوف الملصقات مرة واحدة (الترتيب في `position`).
  Future<void> insertStickers({required List<Map<String, dynamic>> rows});

  /// بيركّب الحزمة عند المستخدم (صف `user_sticker_packs`).
  Future<void> attachPack({required String userId, required String packId});

  /// بيمسح صف الحزمة (التراجع).
  Future<void> deletePack({required String packId});

  /// بيمسح ملفات التخزين اللي اترفعت (التراجع).
  Future<void> removeFiles({required List<String> paths});
}

/// التنفيذ الحقيقي على Supabase.
class SupabaseStickerPackSink implements StickerPackSink {
  SupabaseStickerPackSink({SupabaseClient? client}) : _client = client;

  static const String bucket = 'stickers';

  final SupabaseClient? _client;

  SupabaseClient get _db {
    final injected = _client;
    if (injected != null) return injected;
    return Supabase.instance.client;
  }

  @override
  Future<String> createPack({
    required String ownerId,
    required String name,
    required String publisher,
  }) async {
    final row = await _db
        .from('sticker_packs')
        .insert(<String, dynamic>{
          'owner_id': ownerId,
          'name': name,
          'publisher': publisher,
        })
        .select('id')
        .single();
    return row['id'] as String;
  }

  @override
  Future<void> setTray({
    required String packId,
    required String path,
    required Uint8List bytes,
  }) async {
    await _db.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(
            contentType: 'image/webp',
            upsert: false,
          ),
        );
    await _db
        .from('sticker_packs')
        .update(<String, dynamic>{'tray_path': path}).eq('id', packId);
  }

  @override
  Future<void> uploadSticker({
    required String path,
    required Uint8List bytes,
    String contentType = 'image/webp',
  }) async {
    await _db.storage.from(bucket).uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: contentType,
            upsert: false,
          ),
        );
  }

  @override
  Future<void> insertStickers({
    required List<Map<String, dynamic>> rows,
  }) async {
    await _db.from('stickers').insert(rows);
  }

  @override
  Future<void> attachPack({
    required String userId,
    required String packId,
  }) async {
    await _db.from('user_sticker_packs').insert(<String, dynamic>{
      'user_id': userId,
      'pack_id': packId,
    });
  }

  @override
  Future<void> deletePack({required String packId}) async {
    await _db.from('sticker_packs').delete().eq('id', packId);
  }

  @override
  Future<void> removeFiles({required List<String> paths}) async {
    if (paths.isEmpty) return;
    await _db.storage.from(bucket).remove(paths);
  }
}
