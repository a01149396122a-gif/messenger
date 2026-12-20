import 'package:flutter/material.dart';

import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../theme/app_theme.dart';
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
      padding: EdgeInsets.fromLTRB(context.tokens.spacing.lg, context.tokens.spacing.sm, context.tokens.spacing.sm, 0),
      child: Row(
        children: <Widget>[
          Text('الملصقات', style: context.texts.labelMedium!),
          SizedBox(width: context.tokens.spacing.sm),
          // نسب الترخيص: الحزمة المدمجة من Microsoft Fluent Emoji (MIT).
          Text(
            'Fluent Emoji · MIT',
            style: context.texts.labelSmall!.copyWith(color: context.tokens.textSecondary),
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
    // الارتفاع على قد المحتوى: سقف 340 بس الشيت بيصغر لو فيه ملصقات أقل،
    // فمفيش المساحة الفاضية الكبيرة اللي كانت بتاخد نص الشاشة.
    final rows = packs == null || packs.isEmpty
        ? 2
        : ((packs[_tab < packs.length ? _tab : 0].stickers.length + 4) ~/ 5);
    final wanted = 96 + rows * 80.0;
    final height = wanted.clamp(180.0, 340.0);
    return SafeArea(
      top: false,
      child: SizedBox(
        height: height,
        child: Column(
          children: <Widget>[
            _header(),
            Expanded(
              child: packs == null
                  ? const Center(child: CircularProgressIndicator())
                  : packs.isEmpty
                      ? Center(
                          child: Padding(
                            padding: EdgeInsets.all(context.tokens.spacing.xxl),
                            child: Text(
                              'مفيش ملصقات مثبتة.\nاضغط «استيراد» وهات ملصقاتك من الموبايل.',
                              textAlign: TextAlign.center,
                              style: context.texts.labelSmall!,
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
                                    horizontal: context.tokens.spacing.md,
                                  ),
                                  itemCount: packs.length,
                                  itemBuilder: (context, index) => Padding(
                                    padding: EdgeInsets.all(context.tokens.spacing.xs),
                                    child: ChoiceChip(
                                      label: Text(
                                        packs[index].name,
                                        style: context.texts.labelSmall!,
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
                                padding: EdgeInsets.all(context.tokens.spacing.md),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 4,
                                  mainAxisSpacing: context.tokens.spacing.sm,
                                  crossAxisSpacing: context.tokens.spacing.sm,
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
                                        errorWidget: Icon(
                                          Icons.emoji_emotions_outlined,
                                          color: context.tokens.textSecondary,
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
