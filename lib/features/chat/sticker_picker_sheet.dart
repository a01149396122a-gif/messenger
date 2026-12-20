import 'package:flutter/material.dart';

import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../theme/app_theme.dart';
import '../../theme/design_tokens.dart';
import 'cached_media_image.dart';
import 'sticker_import_sheet.dart';

/// شيت اختيار الملصقات: باكتات المستخدم المثبتة، وكل باكت شبكة ملصقات.
///
/// بيقرا من جداول patch_023 مباشرة. لو مفيش باكت مثبت، بيقولها صريح
/// بدل شاشة فاضية من غير تفسير — وزرار الاستيراد بيفضل ظاهر عشان
/// المستخدم يقدر يبدأ من هنا.
class StickerPickerSheet extends StatefulWidget {
  const StickerPickerSheet({super.key, required this.store, this.importService});

  final StickerStore store;

  /// اختياري: الاختبارات بتعدّي واحد وهمي، والشاشة بتعمل واحد بنفسها.
  final StickerImportService? importService;

  @override
  State<StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<StickerPickerSheet> {
  List<StickerPack>? _packs;
  int _tab = 0;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final packs = await widget.store.installedPacks();
    if (!mounted) return;
    setState(() {
      _packs = packs;
      if (_tab >= packs.length) _tab = 0;
    });
  }

  Future<void> _import() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final added = await startStickerImport(
        context,
        service: widget.importService,
      );
      if (!mounted) return;
      if (added) await _load();
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Widget _header() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Tokens.s16, Tokens.s8, Tokens.s8, 0),
      child: Row(
        children: <Widget>[
          const Text('الملصقات', style: Tokens.label),
          const SizedBox(width: Tokens.s8),
          // نسب الترخيص: الحزمة المدمجة من Microsoft Fluent Emoji (MIT).
          Text(
            'Fluent Emoji · MIT',
            style: Tokens.caption.copyWith(color: Tokens.textMuted),
          ),
          const Spacer(),
          TextButton.icon(
            onPressed: _importing ? null : _import,
            icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
            label: const Text('استيراد'),
          ),
        ],
      ),
    );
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
        child: Column(
          children: <Widget>[
            _header(),
            Expanded(
              child: packs == null
                  ? const Center(child: CircularProgressIndicator())
                  : packs.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(Tokens.s24),
                            child: Text(
                              'مفيش ملصقات مثبتة.\nاضغط «استيراد» وهات ملصقاتك من الموبايل.',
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
                                      label: Text(
                                        packs[index].name,
                                        style: Tokens.caption,
                                      ),
                                      selected: _tab == index,
                                      onSelected: (_) =>
                                          setState(() => _tab = index),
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
                                  final sticker =
                                      packs[_tab].stickers[index];
                                  return InkWell(
                                    onTap: () =>
                                        Navigator.of(context).pop(sticker),
                                    child: RepaintBoundary(
                                      child: sticker.path.startsWith('assets/')
                                          ? Image.asset(
                                              sticker.path,
                                              width: 72,
                                              height: 72,
                                              fit: BoxFit.contain,
                                            )
                                          : CachedMediaImage(
                                        path: sticker.path,
                                        bucket: StickerImportService.bucket,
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
          ],
        ),
      ),
    );
  }
}
