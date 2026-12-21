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
  Future<List<StickerPack>> installedPacks() async {
    final db = _db;
    if (db == null) return <StickerPack>[];
    try {
      final rows = await db
          .from('user_sticker_packs')
          .select('pack_id, sticker_packs(id, name, tray_path)');
      final packs = <StickerPack>[];
      for (final row in rows as List) {
        if (row is! Map) continue;
        final pack = row['sticker_packs'];
        if (pack is! Map) continue;
        packs.add(StickerPack(
          id: pack['id'] as String,
          name: (pack['name'] as String?) ?? 'حزمة',
          trayPath: pack['tray_path'] as String?,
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
}
