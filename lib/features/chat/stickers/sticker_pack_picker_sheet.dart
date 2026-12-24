import 'package:flutter/material.dart';

import '../../../data/sticker_store.dart';
import '../../../design/app_motion.dart';
import '../../../theme/app_theme.dart';
import '../../../theme/tokens.dart';

/// شيت اختيار الحزمة الهدف لبند «إضافة إلى حزمة الملصقات».
///
/// بيرجّع الحزمة اللي المستخدم اختارها، أو null لو قفل الشيت.
/// القايمة بتيجي من الشيت الأب (الحزم اللي المستخدم يقدر يضيف فيها)، فالشيت
/// ده ما بيسألش السيرفر ولا بيفلتر الملكية: عرض وبحث بس.
Future<StickerPack?> showStickerPackTargetSheet(
  BuildContext context, {
  required List<StickerPack> packs,
}) {
  return showAppSheet<StickerPack>(
    context: context,
    scrollBody: false,
    builder: (sheetContext) => _StickerPackTargetSheet(packs: packs),
  );
}

class _StickerPackTargetSheet extends StatefulWidget {
  const _StickerPackTargetSheet({required this.packs});

  final List<StickerPack> packs;

  @override
  State<_StickerPackTargetSheet> createState() => _StickerPackTargetSheetState();
}

class _StickerPackTargetSheetState extends State<_StickerPackTargetSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// بحث بالاسم. مع عشرين حزمة، القايمة بتبقى أطول من إن المستخدم يدوّر
  /// بعينه فيها.
  List<StickerPack> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.packs;
    return <StickerPack>[
      for (final pack in widget.packs)
        if (pack.name.toLowerCase().contains(q)) pack,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final packs = _visible;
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
                key: const Key('sticker-target-close'),
                tooltip: 'قفل',
                icon: const Icon(Icons.close, size: Sizes.iconMd),
                color: context.colors.textSecondary,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                Space.u16,
                0,
                Space.u16,
                Space.u8,
              ),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  'ضيف الملصق لحزمة',
                  style: context.typography.listTitle.copyWith(
                    fontSize: TypeSizes.s15,
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
            ),
            if (widget.packs.isEmpty)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16,
                  Space.u8,
                  Space.u16,
                  Space.u24,
                ),
                child: Text(
                  'مفيش حزمة تانية تضيف فيها. اعمل حزمة أو استورد واحدة الأول.',
                  key: const Key('sticker-target-empty'),
                  style: context.typography.body.copyWith(
                    fontSize: TypeSizes.s14,
                    color: context.colors.textSecondary,
                  ),
                ),
              )
            else ...<Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16,
                  0,
                  Space.u16,
                  Space.u8,
                ),
                child: TextField(
                  key: const Key('sticker-target-search'),
                  controller: _searchController,
                  onChanged: (String value) => setState(() => _query = value),
                  style: context.typography.body.copyWith(
                    fontSize: TypeSizes.s14,
                    color: context.colors.textPrimary,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'بحث باسم الحزمة',
                    prefixIcon: const Icon(Icons.search, size: Sizes.iconSm),
                  ),
                ),
              ),
              if (packs.isEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u16,
                    Space.u8,
                    Space.u16,
                    Space.u24,
                  ),
                  child: Text(
                    'مفيش حزمة بالاسم ده.',
                    key: const Key('sticker-target-no-match'),
                    style: context.typography.body.copyWith(
                      fontSize: TypeSizes.s14,
                      color: context.colors.textSecondary,
                    ),
                  ),
                )
              else
                ConstrainedBox(
                  // الشيت بيقعد قصير حتى لو فيه عشرين حزمة، والقايمة بتسكرول
                  // جوّاه. النسبة من الشاشة مش رقم مثبت.
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.only(bottom: Space.u12),
                    itemCount: packs.length,
                    itemBuilder: (BuildContext context, int index) {
                      final StickerPack pack = packs[index];
                      return InkWell(
                        key: Key('sticker-target-${pack.id}'),
                        onTap: () => Navigator.of(context).pop(pack),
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
                                    pack.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style:
                                        context.typography.listTitle.copyWith(
                                      fontSize: TypeSizes.s15,
                                      color: context.colors.textPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: Space.u8),
                                Text(
                                  '${pack.stickers.length}',
                                  style: context.typography.subtitle.copyWith(
                                    fontSize: TypeSizes.s14,
                                    color: context.colors.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: Space.u8),
                                Icon(
                                  Icons.chevron_left,
                                  size: Sizes.iconMd,
                                  color: context.colors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
