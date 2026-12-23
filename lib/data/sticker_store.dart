import 'package:supabase_flutter/supabase_flutter.dart';

/// ملصق واحد زي ما هو مخزّن على السيرفر.
class StickerItem {
  const StickerItem({required this.id, required this.path, this.emojis = ''});

  final String id;
  final String path;
  final String emojis;
}

/// باكت ملصقات.
class StickerPack {
  const StickerPack({
    required this.id,
    required this.name,
    this.trayPath,
    this.stickers = const <StickerItem>[],
  });

  final String id;
  final String name;
  final String? trayPath;
  final List<StickerItem> stickers;
}

/// قراءة الباكتات المثبتة والملصقات من الجداول اللي patch_023 عملها.
///
/// الملصق نفسه ملف webp في مجلد الباكت على التخزين، والمسار هو الهوية —
/// مش اللينك الموقّع.
class StickerStore {
  StickerStore({SupabaseClient? client}) : _client = client;

  /// مش بنلمس Supabase.instance في الباني: الاختبارات بتبني الشاشة من غير
  /// تهيئة، واللمس هنا كان بيوقعها قبل أي شاشة.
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

  /// الباكتات المثبتة للمستخدم الحالي، وكل واحد معاه ملصقاته.
  ///
  /// الحزم المحذوفة (`deleted_at` مش null، من patch_123) مش بتظهر هنا.
  /// الفلتر على عمود `sticker_packs.deleted_at` في الاستعلام نفسه، مش في
  /// سياسة RLS على `sticker_packs`: شاشة تفاصيل ملصق قديم لازم تلاقي اسم
  /// الحزمة وناشرها حتى لو المالك حذفها.
  Future<List<StickerPack>> installedPacks() async {
    final db = _db;
    if (db == null) return <StickerPack>[];
    try {
      // ١) اللي أنا مركّبه. استعلام عادي على عمود واحد، من غير فلتر جوّه
      //    العلاقة — عشان ما نعتمدش على شكل خاص لفلتر الموارد المدمجة.
      final installedRows =
          await db.from('user_sticker_packs').select('pack_id');
      final installedIds = <String>[
        for (final row in installedRows as List)
          if (row is Map && row['pack_id'] is String)
            row['pack_id'] as String,
      ];
      if (installedIds.isEmpty) return <StickerPack>[];

      // ٢) الحزم نفسها، من غير المحذوف.
      final packRows = await db
          .from('sticker_packs')
          .select('id, name, tray_path, deleted_at')
          .inFilter('id', installedIds)
          .isFilter('deleted_at', null);
      final packs = <StickerPack>[];
      for (final row in packRows as List) {
        if (row is! Map) continue;
        // حزام أمان تاني لو السيرفر رجّع صف محذوف (نسخة أقدم مثلاً):
        // الحزمة ما تدخلش القايمة بأي حال.
        if (row['deleted_at'] != null) continue;
        packs.add(StickerPack(
          id: row['id'] as String,
          name: (row['name'] as String?) ?? 'حزمة',
          trayPath: row['tray_path'] as String?,
        ));
      }
      if (packs.isEmpty) return packs;
      final ids = packs.map((p) => p.id).toList();
      final stickerRows = await db
          .from('stickers')
          .select('id, pack_id, path, emojis, position')
          .inFilter('pack_id', ids)
          .order('position');
      final byPack = <String, List<StickerItem>>{};
      for (final row in stickerRows as List) {
        if (row is! Map) continue;
        final packId = row['pack_id'] as String?;
        if (packId == null) continue;
        (byPack[packId] ??= <StickerItem>[]).add(StickerItem(
          id: row['id'] as String,
          path: (row['path'] as String?) ?? '',
          emojis: (row['emojis'] as String?) ?? '',
        ));
      }
      return <StickerPack>[
        for (final pack in packs)
          StickerPack(
            id: pack.id,
            name: pack.name,
            trayPath: pack.trayPath,
            stickers: byPack[pack.id] ?? const <StickerItem>[],
          ),
      ];
    } catch (_) {
      // الجداول موجودة من patch_023، بس لو حصل أي خطأ الشات شغال عادي
      return <StickerPack>[];
    }
  }

  /// حذف حزمة من عندي أنا.
  ///
  /// السيرفر (patch_123) بيمسح صف التركيب بتاعي، وبعدين بيعمل soft-delete
  /// على الحزمة لو أنا مالكها ومفيش حد تاني لسه مركّبها. ملفات التخزين مش
  /// بتتلمس: الملصقات اللي اتبعتت في رسايل بتقرا الملف من مساره، فحذفه
  /// بيكسرها.
  ///
  /// بيرمي لو العملية فشلت — الشيت بيعرض الخطأ ويسيب الحزمة مكانها.
  Future<void> removePack(String packId) async {
    final db = _db;
    if (db == null) throw StateError('not signed in');
    await db.rpc(
      'remove_user_sticker_pack',
      params: <String, dynamic>{'p_pack': packId},
    );
  }
}
