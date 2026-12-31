import 'package:flutter/material.dart';

import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'cached_media_image.dart';

/// «عرض حزمة الملصقات» — كل ملصقات حزمة واحدة في شبكة.
///
/// الصف ده موجود في فريم `g_305`؛ الشاشة نفسها مش في الفريم، فمبنية بنفس
/// شبكة اللوحة (٤ أعمدة) وبنفس بلاطة الملصق.
class StickerPackPreviewScreen extends StatelessWidget {
  const StickerPackPreviewScreen({super.key, required this.pack});

  final StickerPack pack;

  static Route<void> route(StickerPack pack) => AppPageRoute<void>(
        builder: (_) => StickerPackPreviewScreen(pack: pack),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: SettingsAppBar(pack.name),
      body: pack.stickers.isEmpty
          ? Center(
              child: Text(
                'الحزمة دي مفيهاش ملصقات',
                style: context.typography.subtitle.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(Space.u12),
              itemCount: pack.stickers.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: Space.u8,
                crossAxisSpacing: Space.u8,
              ),
              itemBuilder: (context, index) {
                final sticker = pack.stickers[index];
                // الاسم فيه رقم البلاطة: كل الملصقات كانت بتعلن «ملصق»
                // وبس، فقارئ الشاشة ما بيفرّقش بينهم.
                final String label = 'ملصق ${Ar.number(index + 1)} '
                    'من ${Ar.number(pack.stickers.length)}';
                return RepaintBoundary(
                  child: sticker.path.startsWith('assets/')
                      ? LayoutBuilder(
                          builder: (BuildContext context, BoxConstraints c) {
                            final double side =
                                c.maxWidth.isFinite ? c.maxWidth : 64;
                            return Image(
                              image: assetDecoded(
                                sticker.path,
                                logicalWidth: side,
                                devicePixelRatio:
                                    MediaQuery.devicePixelRatioOf(context),
                              ),
                              fit: BoxFit.contain,
                              semanticLabel: label,
                            );
                          },
                        )
                      : CachedMediaImage(
                          path: sticker.path,
                          semanticLabel: label,
                          bucket: StickerImportService.bucket,
                          fit: BoxFit.contain,
                          alwaysLoad: true,
                          errorWidget: Icon(
                            Icons.emoji_emotions_outlined,
                            color: context.colors.textSecondary,
                          ),
                        ),
                );
              },
            ),
    );
  }
}
