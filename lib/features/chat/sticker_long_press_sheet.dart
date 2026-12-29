import 'package:flutter/material.dart';

import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'cached_media_image.dart';

/// شيت الضغط المطوّل على ملصق (فريم `g_305`).
///
/// الفريم: X فوق، الملصق كبير في النص، اسم الحزمة وعدّادها وقلب المفضلة
/// تحته، وبعدين صفوف الإجراءات بفواصل رفيعة.
///
/// الصفوف اللي اتعملت هي اللي ليها فعل حقيقي عندنا:
/// - المفضلة (`StickerStore.toggleFavorite`).
/// - «إضافة إلى حزمة الملصقات» (`StickerStore.addStickerToPack`، patch_140).
/// - «تعديل» (`StickerStore.updateStickerEmojis`، patch_140).
/// - عرض حزمة الملصقات (شاشة الحزمة).
/// - نقل الحزمة إلى الأعلى (`StickerStore.reorderInstalledPacks`).
/// - «إزالة» (`StickerStore.deleteSticker`).
///
/// البندين بتوع patch_140 بيظهروا بس لو الشيت عرف إن الدالة والصلاحية
/// موجودين على السيرفر (`StickerCapabilities`). لو الباتش مش مطبَّق، أو
/// الملصق مدمج (مالوش صف في `stickers`)، البند ما بيتـرسمش خالص: زرار
/// بيفتح على الفاضي أو بيفشل أسوأ من صف ناقص.
Future<void> showStickerActions(
  BuildContext context, {
  required StickerPack pack,
  required StickerItem sticker,
  required bool isFavorite,
  required bool canFavorite,
  required bool canReorder,
  required bool canDelete,
  required Future<void> Function() onToggleFavorite,
  required VoidCallback onOpenPack,
  required Future<void> Function() onMoveToTop,
  required Future<void> Function() onDelete,
  bool canAddToPack = false,
  bool canEdit = false,
  bool canOpenPack = true,
  bool sharedAcrossPacks = false,
  Future<void> Function()? onAddToPack,
  Future<void> Function()? onEdit,
}) {
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    // الشيت بقى فيه ٦ صفوف + معاينة الملصق، وعلى شاشة قصيرة بيتعدّى الشاشة.
    // التمرير هنا أضمن من قص الصفوف.
    scrollBody: false,
    builder: (sheetContext) => _StickerActionSheet(
      pack: pack,
      sticker: sticker,
      isFavorite: isFavorite,
      canFavorite: canFavorite,
      canReorder: canReorder,
      canDelete: canDelete,
      canAddToPack: canAddToPack && onAddToPack != null,
      canEdit: canEdit && onEdit != null,
      canOpenPack: canOpenPack,
      sharedAcrossPacks: sharedAcrossPacks,
      onToggleFavorite: onToggleFavorite,
      onOpenPack: onOpenPack,
      onMoveToTop: onMoveToTop,
      onDelete: onDelete,
      onAddToPack: onAddToPack,
      onEdit: onEdit,
    ),
  );
}

class _StickerActionSheet extends StatefulWidget {
  const _StickerActionSheet({
    required this.pack,
    required this.sticker,
    required this.isFavorite,
    required this.canFavorite,
    required this.canReorder,
    required this.canDelete,
    required this.canAddToPack,
    required this.canEdit,
    required this.canOpenPack,
    required this.sharedAcrossPacks,
    required this.onToggleFavorite,
    required this.onOpenPack,
    required this.onMoveToTop,
    required this.onDelete,
    this.onAddToPack,
    this.onEdit,
  });

  final StickerPack pack;
  final StickerItem sticker;
  final bool isFavorite;
  final bool canFavorite;
  final bool canReorder;
  final bool canDelete;
  final bool canAddToPack;
  final bool canEdit;
  final bool canOpenPack;

  /// الملصق موجود في أكتر من حزمة (نفس المسار). ساعتها «إزالة» بتشيله من
  /// الحزمة دي بس، والحزم التانية بتفضل فيها — والرسالة لازم تقول كده.
  final bool sharedAcrossPacks;

  final Future<void> Function() onToggleFavorite;
  final VoidCallback onOpenPack;
  final Future<void> Function() onMoveToTop;
  final Future<void> Function() onDelete;
  final Future<void> Function()? onAddToPack;
  final Future<void> Function()? onEdit;

  @override
  State<_StickerActionSheet> createState() => _StickerActionSheetState();
}

class _StickerActionSheetState extends State<_StickerActionSheet> {
  late bool _favorite = widget.isFavorite;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.r24),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                key: const Key('sticker-actions-close'),
                tooltip: 'قفل',
                icon: const Icon(Icons.close, size: Sizes.iconMd),
                color: context.colors.textSecondary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            _stickerPreview(),
            const SizedBox(height: Space.u12),
            _packLine(),
            const SizedBox(height: Space.u8),
            Divider(
              height: Sizes.hairlineDivider,
              thickness: Sizes.hairlineDivider,
              color: context.colors.border,
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (widget.canFavorite)
                      _row(
                        key: const Key('sticker-action-favorite'),
                        icon:
                            _favorite ? Icons.favorite : Icons.favorite_border,
                        label: _favorite ? 'شيل من المفضلة' : 'ضيف للمفضلة',
                        color: _favorite ? context.colors.accentGold : null,
                        onTap: () async {
                          await widget.onToggleFavorite();
                          if (!mounted) return;
                          setState(() => _favorite = !_favorite);
                        },
                      ),
                    if (widget.canAddToPack)
                      _row(
                        key: const Key('sticker-action-add-to-pack'),
                        icon: Icons.add_box_outlined,
                        label: 'إضافة إلى حزمة الملصقات',
                        onTap: () async {
                          final Future<void> Function()? run =
                              widget.onAddToPack;
                          if (run == null) return;
                          Navigator.of(context).pop();
                          await run();
                        },
                      ),
                    if (widget.canEdit)
                      _row(
                        key: const Key('sticker-action-edit'),
                        icon: Icons.edit_outlined,
                        label: 'تعديل',
                        onTap: () async {
                          final Future<void> Function()? run = widget.onEdit;
                          if (run == null) return;
                          Navigator.of(context).pop();
                          await run();
                        },
                      ),
                    if (widget.canOpenPack)
                      _row(
                        key: const Key('sticker-action-open-pack'),
                        icon: Icons.grid_view_rounded,
                        label: 'عرض حزمة الملصقات',
                        onTap: () {
                          Navigator.of(context).pop();
                          widget.onOpenPack();
                        },
                      ),
                    if (widget.canReorder)
                      _row(
                        key: const Key('sticker-action-move-top'),
                        icon: Icons.arrow_circle_up_outlined,
                        label: 'نقل إلى الأعلى',
                        onTap: () async {
                          Navigator.of(context).pop();
                          await widget.onMoveToTop();
                        },
                      ),
                    if (widget.canDelete)
                      _row(
                        key: const Key('sticker-action-delete'),
                        icon: Icons.delete_outline,
                        label: 'إزالة',
                        color: context.colors.danger,
                        onTap: () async {
                          final NavigatorState navigator =
                              Navigator.of(context);
                          final sure = await showAppDialog<bool>(
                            context: context,
                            builder: (dialogContext) => AlertDialog(
                              title: const Text('تشيل الملصق؟'),
                              content: Text(
                                widget.sharedAcrossPacks
                                    ? 'هيتشال من الحزمة دي بس. الحزم التانية اللي فيها '
                                        'نفس الملصق مش هتتأثر، ولا الرسايل اللي اتبعتت بيه.'
                                    : 'هيتشال من الحزمة، والرسايل اللي اتبعتت بيه مش هتتأثر.',
                              ),
                              actions: <Widget>[
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(false),
                                  child: const Text('إلغاء'),
                                ),
                                TextButton(
                                  onPressed: () =>
                                      Navigator.of(dialogContext).pop(true),
                                  child: const Text('شيله'),
                                ),
                              ],
                            ),
                          );
                          if (sure != true || !mounted) return;
                          navigator.pop();
                          await widget.onDelete();
                        },
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stickerPreview() {
    const double side = Sizes.stickerDisplaySide;
    return SizedBox(
      height: side,
      child: Center(
        child: widget.sticker.path.startsWith('assets/')
            ? Image.asset(
                widget.sticker.path,
                width: side,
                height: side,
                fit: BoxFit.contain,
                semanticLabel: 'ملصق',
              )
            : CachedMediaImage(
                path: widget.sticker.path,
                semanticLabel: 'ملصق',
                bucket: StickerImportService.bucket,
                width: side,
                height: side,
                fit: BoxFit.contain,
                alwaysLoad: true,
                errorWidget: Icon(
                  Icons.emoji_emotions_outlined,
                  color: context.colors.textSecondary,
                ),
              ),
      ),
    );
  }

  /// اسم الحزمة + عدد ملصقاتها + قلب المفضلة، زي الفريم.
  Widget _packLine() {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Flexible(
            child: Text(
              widget.pack.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.typography.listTitle.copyWith(
                fontSize: TypeSizes.s15,
                color: context.colors.textPrimary,
              ),
            ),
          ),
          const SizedBox(width: Space.u8),
          Text(
            '${widget.pack.stickers.length}',
            style: context.typography.subtitle.copyWith(
              fontSize: TypeSizes.s14,
              color: context.colors.textSecondary,
            ),
          ),
          if (widget.canFavorite) ...<Widget>[
            const SizedBox(width: Space.u8),
            Icon(
              _favorite ? Icons.favorite : Icons.favorite_border,
              size: Sizes.iconXs,
              color: _favorite
                  ? context.colors.accentGold
                  : context.colors.textSecondary,
            ),
          ],
        ],
      ),
    );
  }

  Widget _row({
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color? color,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: SizedBox(
        height: Sizes.stickerRowHeight,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: Space.u16,
          ),
          child: Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  label,
                  style: context.typography.listTitle.copyWith(
                    fontSize: TypeSizes.s15,
                    color: color ?? context.colors.textPrimary,
                  ),
                ),
              ),
              Icon(
                icon,
                size: Sizes.iconMd,
                color: color ?? context.colors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
