import 'package:flutter/services.dart';

import 'sticker_store.dart';

/// حزمة الملصقات المدمجة (Microsoft Fluent Emoji 3D، MIT).
///
/// بتتقرا من أصول التطبيق مش من الشبكة، وبتظهر كأول تاب لكل المستخدمين.
/// الأصول محفوظة بأسمائها الأصلية، فمفيش إعادة ترميز ولا تغيير في الملفات.
class BuiltinStickers {
  BuiltinStickers._();

  static const String packId = 'builtin-fluent';
  static const String packName = 'Fluent';
  static const String assetDir = 'assets/stickers/fluent';

  /// الحزمة كاملة من قايمة الأصول الفعلية (مش قايمة مكتوبة بالإيد،
  /// عشان أي ملف يتشال أو يتضاف يبان لوحده).
  static StickerPack pack(List<String> assetKeys) => StickerPack(
        id: packId,
        name: packName,
        stickers: <StickerItem>[
          for (final key in assetKeys)
            StickerItem(
              id: key.split('/').last.replaceAll('.webp', ''),
              path: key,
            ),
        ],
      );

  /// هل المسار ده ملصق مدمج (جاي من الأصول مش من الباكت)؟
  static bool isBuiltinPath(String path) => path.startsWith(assetDir);

  /// باكت الملصق من مساره.
  ///
  /// ملصق السيرفر مساره `<uid>/<pack>/<file>`، والملصق المدمج مساره في
  /// الأصول (`assets/stickers/fluent/...`) فالباكت هو باكت الحزمة.
  static String packIdForPath(String path) {
    if (isBuiltinPath(path)) return packId;
    final parts = path.split('/');
    return parts.length > 2 ? parts[1] : '';
  }

  /// كل ملفات الحزمة الموجودة فعلًا في الأصول.
  static Future<List<String>> available() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final keys = manifest.listAssets();
      return <String>[
        for (final key in keys)
          if (key.startsWith(assetDir) && key.endsWith('.webp')) key,
      ]..sort();
    } catch (_) {
      return const <String>[];
    }
  }
}
