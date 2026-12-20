import 'package:flutter/material.dart';

import '../../data/sticker_store.dart';
import '../../theme/app_theme.dart';
import 'cached_media_image.dart';

/// شيت اختيار الملصقات: باكتات المستخدم المثبتة، وكل باكت شبكة ملصقات.
///
/// بيقرا من جداول patch_023 مباشرة. لو مفيش باكت مثبت، بيقولها صريح
/// بدل شاشة فاضية من غير تفسير.
class StickerPickerSheet extends StatefulWidget {
  const StickerPickerSheet({super.key, required this.store});

  final StickerStore store;

  @override
  State<StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<StickerPickerSheet> {
  List<StickerPack>? _packs;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final packs = await widget.store.installedPacks();
    if (!mounted) return;
    setState(() => _packs = packs);
  }

  @override
  Widget build(BuildContext context) {
    final packs = _packs;
    final t = context.tokens;
    final texts = context.texts;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 340,
        child: packs == null
            ? const Center(child: CircularProgressIndicator())
            : packs.isEmpty
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(t.spacing.xxl),
                      child: Text(
                        'مفيش ملصقات مثبتة.\nلما تضيف باكت، ملصقاته هتظهر هنا.',
                        textAlign: TextAlign.center,
                        style: texts.bodyMedium,
                      ),
                    ),
                  )
                : Column(
                    children: <Widget>[
                      if (packs.length > 1)
                        SizedBox(
                          height: 44,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            padding: EdgeInsets.symmetric(
                              horizontal: t.spacing.md,
                            ),
                            itemCount: packs.length,
                            itemBuilder: (context, index) => Padding(
                              padding: EdgeInsets.all(t.spacing.xs),
                              child: ChoiceChip(
                                label: Text(
                                  packs[index].name,
                                  style: texts.labelMedium,
                                ),
                                selected: _tab == index,
                                onSelected: (_) => setState(() => _tab = index),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: GridView.builder(
                          padding: EdgeInsetsDirectional.fromSTEB(
                            t.spacing.md,
                            t.spacing.md,
                            t.spacing.md,
                            t.spacing.lg,
                          ),
                          // شبكة الملصقات: 4 أعمدة بفجوة 8 زي المواصفات.
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: t.spacing.sm,
                            crossAxisSpacing: t.spacing.sm,
                          ),
                          itemCount: packs[_tab].stickers.length,
                          itemBuilder: (context, index) {
                            final sticker = packs[_tab].stickers[index];
                            return InkWell(
                              onTap: () => Navigator.of(context).pop(sticker),
                              child: RepaintBoundary(
                                child: CachedMediaImage(
                                  path: sticker.path,
                                  width: 72,
                                  height: 72,
                                  fit: BoxFit.contain,
                                  errorWidget: Icon(
                                    Icons.emoji_emotions_outlined,
                                    color: t.textSecondary,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
