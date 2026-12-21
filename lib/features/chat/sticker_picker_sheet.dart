import 'package:flutter/material.dart';

import '../../data/builtin_stickers.dart';
import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_empty_state.dart';
import 'cached_media_image.dart';
import 'sticker_import_sheet.dart';
import '../../theme/design_tokens.dart';

/// شيت اختيار الملصقات: الحزمة المدمجة، وبعدها باكتات المستخدم المثبتة.
///
/// الحزمة المدمجة (Fluent) بتتقرا من أصول التطبيق — مفيش شبكة ومفيش
/// تسجيل دخول — وبتتحط أول تاب دايماً، فالشيت مش بيفضل فاضي لأي مستخدم
/// جديد ولا على الويب. باكتات السيرفر من جداول patch_023 بتتحط بعدها،
/// وزرار الاستيراد بيفضل ظاهر عشان المستخدم يضيف اللي عنده.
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
    // الحزمة المدمجة الأول (من الأصول، متاحة على كل منصة)، وبعدها
    // باكتات المستخدم من السيرفر. لو الأصول مش موجودة لأي سبب بترجع
    // فاضية والشيت بيكمّل بباكتات السيرفر عادي.
    final builtin = await _builtinPack();
    final server = await widget.store.installedPacks();
    if (!mounted) return;
    final packs = <StickerPack>[
      if (builtin != null) builtin,
      ...server,
    ];
    setState(() {
      _packs = packs;
      if (_tab >= packs.length) _tab = 0;
    });
  }

  Future<StickerPack?> _builtinPack() async {
    try {
      final keys = await BuiltinStickers.available();
      if (keys.isEmpty) return null;
      return BuiltinStickers.pack(keys);
    } catch (_) {
      return null;
    }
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
      padding: EdgeInsets.fromLTRB(context.spacing.lg, context.spacing.sm, context.spacing.sm, Space.u0),
      // العنوان وسطر الترخيص بيلفّوا/يتقصّوا بدل ما يدفعوا زرار الاستيراد
      // برّه الشاشة على 320 بتكبير نص كبير.
      child: Row(
        children: <Widget>[
          Text('الملصقات', style: context.texts.labelMedium!),
          SizedBox(width: context.spacing.sm),
          // نسب الترخيص: الحزمة المدمجة من Microsoft Fluent Emoji (MIT).
          Flexible(
            child: Text(
              'Fluent Emoji · MIT',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.texts.labelSmall!
                  .copyWith(color: context.colors.textSecondary),
            ),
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
                      ? AppEmptyState(
                          icon: Icons.emoji_emotions_outlined,
                          title: 'مفيش ملصقات لسه',
                          description:
                              'اضغط «استيراد» وهات الملصقات اللي عندك من '
                              'الصور على جهازك، وبتفضل معاك في كل الأجهزة.',
                          actionLabel: 'استيراد ملصقات',
                          onAction: _importing ? null : _import,
                        )
                      : Column(
                          children: <Widget>[
                            if (packs.length > 1)
                              SizedBox(
                                height: 44,
                                child: ListView.builder(
                                  scrollDirection: Axis.horizontal,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: context.spacing.md,
                                  ),
                                  itemCount: packs.length,
                                  itemBuilder: (context, index) => Padding(
                                    padding: EdgeInsets.all(context.spacing.xs),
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
                                padding: EdgeInsets.all(context.spacing.md),
                                // حد أقصى لعرض الخانة: على شاشة عريضة
                                // (أو شيت بقى scroll-controlled) الأربع
                                // خانات كانوا بيتوسّعوا لـ٣٥٠ بكسل للملصق.
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: 96,
                                  mainAxisSpacing: Space.u8,
                                  crossAxisSpacing: Space.u8,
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
                                              semanticLabel: 'ملصق',
                                              width: 72,
                                              height: 72,
                                              fit: BoxFit.contain,
                                            )
                                          : CachedMediaImage(
                                        path: sticker.path,
                                        semanticLabel: 'ملصق',
                                        bucket: StickerImportService.bucket,
                                        width: 72,
                                        height: 72,
                                        fit: BoxFit.contain,
                                        // المستخدم فتح معرض الملصقات بنفسه:
                                        // ده تحميل صريح، مش تنزيل تلقائي.
                                        alwaysLoad: true,
                                        errorWidget: Icon(
                                          Icons.emoji_emotions_outlined,
                                          color: context.colors.textSecondary,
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
