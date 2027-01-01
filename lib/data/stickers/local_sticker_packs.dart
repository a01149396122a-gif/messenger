import '../sticker_store.dart';
import 'sticker_repository.dart';

/// الحزم المستوردة من تطبيقات الملصقات، بالشكل اللي شيت الملصقات بيفهمه.
///
/// الحزم دي محلية بالكامل (ملفات WebP على الجهاز + SQLite)، فبتتقرا من
/// غير أي نداء شبكة، وبتظهر مع الحزم التانية في نفس الشيت.
class LocalStickerPacks {
  LocalStickerPacks._();

  static final LocalStickerPacks instance = LocalStickerPacks._();

  /// بادئة معرّف الحزمة المحلية. الشيت بيعرف منها إن الحزمة دي مش من
  /// السيرفر: مالهاش ترتيب ولا حذف عن طريق Supabase.
  static const String idPrefix = 'local:';

  static bool isLocalId(String id) => id.startsWith(idPrefix);

  /// مفتاح الحزمة الأصلي من معرّفها في الشيت.
  static String packKeyOf(String id) =>
      isLocalId(id) ? id.substring(idPrefix.length) : '';

  /// كل الحزم المستوردة جاهزة للعرض. بترجع فاضية لو المنصة مش أندرويد.
  Future<List<StickerPack>> packs() async {
    final summaries = await StickerRepository.instance.listPacks();
    final result = <StickerPack>[];
    for (final summary in summaries) {
      // القايمة بترجع ملخصات من غير ملصقات، والشيت محتاج الملصقات نفسها.
      try {
        final full = await StickerRepository.instance.getPack(summary.packKey);
        final pack = full ?? summary;
        if (pack.stickers.isEmpty) continue;
        result.add(_toStickerPack(pack));
      } catch (_) {
        // حزمة واحدة بايظة (مسار ملف اتشال، صف تالف) مش المفروض تخفي
        // باقي الحزم.
        continue;
      }
    }
    return result;
  }

  StickerPack _toStickerPack(ImportedStickerPack pack) => StickerPack(
        id: '$idPrefix${pack.packKey}',
        name: pack.name,
        stickers: <StickerItem>[
          for (final sticker in pack.stickers)
            StickerItem(
              id: '$idPrefix${pack.packKey}:${sticker.fileName}',
              path: sticker.absolutePath,
              emojis: sticker.emojis.join(' '),
              localFilePath: sticker.absolutePath,
              localPackKey: pack.packKey,
              localPackName: pack.name,
            ),
        ],
      );
}
