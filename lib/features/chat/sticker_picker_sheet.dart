import 'package:flutter/material.dart';

import '../../data/sticker_store.dart';
import '../../theme/design_tokens.dart';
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
    return SafeArea(
      top: false,
      child: SizedBox(
        height: 340,
        child: packs == null
            ? const Center(child: CircularProgressIndicator())
            : packs.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(Tokens.s24),
                      child: Text(
                        'مفيش ملصقات مثبتة.\nلما تضيف باكت، ملصقاته هتظهر هنا.',
                        textAlign: TextAlign.center,
                        style: Tokens.caption,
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
                            padding: const EdgeInsets.symmetric(
                              horizontal: Tokens.s12,
                            ),
                            itemCount: packs.length,
                            itemBuilder: (context, index) => Padding(
                              padding: const EdgeInsets.all(Tokens.s4),
                              child: ChoiceChip(
                                label: Text(packs[index].name, style: Tokens.caption),
                                selected: _tab == index,
                                onSelected: (_) => setState(() => _tab = index),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: GridView.builder(
                          padding: const EdgeInsets.all(Tokens.s12),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 4,
                            mainAxisSpacing: Tokens.s8,
                            crossAxisSpacing: Tokens.s8,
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
                                  errorWidget: const Icon(
                                    Icons.emoji_emotions_outlined,
                                    color: Tokens.textSecondary,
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
