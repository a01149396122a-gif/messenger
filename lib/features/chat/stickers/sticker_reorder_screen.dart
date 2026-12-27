import 'package:flutter/material.dart';

import '../../../data/sticker_import_service.dart';
import '../../../data/sticker_store.dart';
import '../../../design/app_motion.dart';
import '../../../design/widgets/app_filled_button.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';
import '../cached_media_image.dart';

/// «ترتيب الملصقات» جوه حزمة واحدة: سحب الصفوف لأعلى/لأسفل، وبعدين حفظ.
///
/// بترجّع القايمة بترتيبها الجديد، أو null لو المستخدم قفل من غير حفظ.
/// الحفظ نفسه على السيرفر (`reorder_pack_stickers`، patch_141) مسؤولية
/// اللي فتح الشاشة، عشان يقدر يرجّع الترتيب القديم لو النداء فشل.
Future<List<StickerItem>?> showStickerReorderScreen(
  BuildContext context, {
  required StickerPack pack,
}) {
  return Navigator.of(context).push<List<StickerItem>>(
    AppPageRoute<List<StickerItem>>(
      builder: (_) => StickerReorderScreen(pack: pack),
    ),
  );
}

class StickerReorderScreen extends StatefulWidget {
  const StickerReorderScreen({super.key, required this.pack});

  final StickerPack pack;

  @override
  State<StickerReorderScreen> createState() => _StickerReorderScreenState();
}

class _StickerReorderScreenState extends State<StickerReorderScreen> {
  late final List<StickerItem> _items = List<StickerItem>.of(
    widget.pack.stickers,
  );

  void _onReorder(int oldIndex, int newIndex) {
    setState(() {
      // ReorderableListView بيدي newIndex على أساس القايمة قبل الشيل.
      if (newIndex > oldIndex) newIndex -= 1;
      final StickerItem moved = _items.removeAt(oldIndex);
      _items.insert(newIndex, moved);
    });
  }

  /// تحريك صف بزرار لفوق/لتحت. نفس اللي السحب بيعمله، بس متاح لمستخدم
  /// مش قادر يسحب (قارئ شاشة، إيد واحدة).
  void _move(int index, int delta) {
    final int target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() {
      final StickerItem moved = _items.removeAt(index);
      _items.insert(target, moved);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ترتيب الملصقات')),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u8,
                Space.u16,
                Space.u8,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  widget.pack.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.typography.subtitle.copyWith(
                    fontSize: TypeSizes.s14,
                    color: context.colors.textSecondary,
                  ),
                ),
              ),
            ),
            Expanded(
              child: _items.isEmpty
                  ? Center(
                      child: Text(
                        'الحزمة دي مفيهاش ملصقات',
                        style: context.typography.subtitle.copyWith(
                          color: context.colors.textSecondary,
                        ),
                      ),
                    )
                  : ReorderableListView.builder(
                      buildDefaultDragHandles: false,
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.u12,
                      ),
                      itemCount: _items.length,
                      onReorder: _onReorder,
                      itemBuilder: (BuildContext context, int index) {
                        final StickerItem sticker = _items[index];
                        return _row(sticker, index);
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                Space.u8,
                Space.u16,
                Space.u16,
              ),
              child: SizedBox(
                width: double.infinity,
                child: AppFilledButton(
                  key: const Key('sticker-reorder-save'),
                  onPressed: () => Navigator.of(context).pop(
                    List<StickerItem>.of(_items),
                  ),
                  child: const Text('حفظ الترتيب'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(StickerItem sticker, int index) {
    return SizedBox(
      key: ValueKey<String>('sticker-reorder-row-${sticker.id}'),
      height: Sizes.stickerRowHeight,
      child: Row(
        children: <Widget>[
          SizedBox(
            width: Sizes.avatarSm,
            height: Sizes.avatarSm,
            child: sticker.path.startsWith('assets/')
                ? Image.asset(
                    sticker.path,
                    fit: BoxFit.contain,
                    semanticLabel: 'ملصق',
                  )
                : CachedMediaImage(
                    path: sticker.path,
                    semanticLabel: 'ملصق',
                    bucket: StickerImportService.bucket,
                    fit: BoxFit.contain,
                    alwaysLoad: true,
                    errorWidget: Icon(
                      Icons.emoji_emotions_outlined,
                      color: context.colors.textSecondary,
                    ),
                  ),
          ),
          const SizedBox(width: Space.u12),
          Expanded(
            child: Text(
              sticker.emojis.isEmpty ? 'ملصق ${index + 1}' : sticker.emojis,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.typography.listTitle.copyWith(
                fontSize: TypeSizes.s15,
                color: context.colors.textPrimary,
              ),
            ),
          ),
          ReorderableDragStartListener(
            key: ValueKey<String>('sticker-reorder-handle-${sticker.id}'),
            index: index,
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(
                horizontal: Space.u8,
                vertical: Space.u12,
              ),
              child: Icon(
                Icons.drag_handle,
                size: Sizes.iconMd,
                color: context.colors.textSecondary,
              ),
            ),
          ),
          IconButton(
            key: ValueKey<String>('sticker-reorder-up-${sticker.id}'),
            tooltip: 'لفوق',
            icon: const Icon(Icons.keyboard_arrow_up),
            iconSize: Sizes.iconMd,
            color: context.colors.textSecondary,
            visualDensity: VisualDensity.compact,
            onPressed: index == 0 ? null : () => _move(index, -1),
          ),
          IconButton(
            key: ValueKey<String>('sticker-reorder-down-${sticker.id}'),
            tooltip: 'لتحت',
            icon: const Icon(Icons.keyboard_arrow_down),
            iconSize: Sizes.iconMd,
            color: context.colors.textSecondary,
            visualDensity: VisualDensity.compact,
            onPressed:
                index == _items.length - 1 ? null : () => _move(index, 1),
          ),
        ],
      ),
    );
  }
}
