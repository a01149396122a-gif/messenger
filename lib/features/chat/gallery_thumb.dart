import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'cached_media_image.dart';

/// مصغّرة واحدة في شبكة المعرض.
///
/// فُصلت من `media_gallery_screen.dart` عشان تتست لوحدها: العيب اللي كانت
/// بتعمله (رسم أصل مدمج عبر مسار التخزين → «تعذّر التحميل» دايمًا) رجع
/// قبل كده، ومحتاج حارس صغير يمنعه.
///
/// - مسار بيبدأ بـ`assets/` (ملصقات): من الأصول بـ[assetDecoded] — **نفس
///   طريقة فقاعة الملصق في الشات**، مش طريقة تانية.
/// - مسار تاني: [CachedMediaImage] على التخزين/الشبكة.
class GalleryThumb extends StatelessWidget {
  const GalleryThumb({
    super.key,
    required this.path,
    this.alwaysLoad = false,
  });

  /// مسار المصغّرة أو الملف. `null` = مفيش مسار، بنعرض أيقونة.
  final String? path;

  /// تنزيل المصغّرة الحقيقية من غير دوس.
  final bool alwaysLoad;

  @override
  Widget build(BuildContext context) {
    final String? path = this.path;
    if (path == null) return const _MissingThumb();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints tile) {
        if (path.startsWith('assets/')) {
          return Image(
            image: assetDecoded(
              path,
              logicalWidth: tile.maxWidth,
              logicalHeight: tile.maxHeight,
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
            ),
            width: tile.maxWidth,
            height: tile.maxHeight,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => const _MissingThumb(),
          );
        }
        return CachedMediaImage(
          path: path,
          width: tile.maxWidth,
          height: tile.maxHeight,
          fit: BoxFit.cover,
          alwaysLoad: alwaysLoad,
        );
      },
    );
  }
}

class _MissingThumb extends StatelessWidget {
  const _MissingThumb();

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: context.colors.card,
      child: Icon(
        Icons.broken_image_outlined,
        color: context.colors.textDisabled,
      ),
    );
  }
}
