import 'package:flutter/material.dart';

import '../../data/builtin_stickers.dart';
import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../design/app_motion.dart';
import '../../theme/app_theme.dart';
import '../../widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'cached_media_image.dart';
import 'sticker_import_sheet.dart';
import '../../theme/design_tokens.dart';

/// سكيليتون شبكة الملصقات: بلاطات بلون [AppColors.skeletonBase] بنفس المقاس.
class _StickerSkeletonGrid extends StatelessWidget {
  const _StickerSkeletonGrid();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.all(Space.u12),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: Sizes.stickerTileMin,
        mainAxisSpacing: Space.u8,
        crossAxisSpacing: Space.u8,
      ),
      itemCount: 12,
      itemBuilder: (context, index) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.skeletonBase,
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
      ),
    );
  }
}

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

  /// فشل قراءة الباكتات: بيتعرض سطر أحمر تحت الشبكة بدل شيت فاضي ساكت.
  String? _error;

  /// الحزمة اللي بيتنفذ عليها الحذف دلوقتي — بتمنع ضغطة تانية وقت النداء.
  String? _removing;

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
    List<StickerPack> server;
    try {
      server = await widget.store.installedPacks();
    } catch (_) {
      if (mounted) {
        setState(() {
          _packs = _packs ?? const <StickerPack>[];
          _error = 'مش قادر أجيب الملصقات دلوقتي — جرّب تاني.';
        });
      }
      return;
    }
    if (!mounted) return;
    final packs = <StickerPack>[
      if (builtin != null) builtin,
      ...server,
    ];
    setState(() {
      _packs = packs;
      _error = null;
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

  /// حذف حزمة: تأكيد بسيط، وبعدين نداء السيرفر.
  ///
  /// الحزمة **مش** بتتشال من القايمة غير بعد ما السيرفر يوافق؛ لو النداء
  /// فشل بترجع زي ما هي وبيتعرض سطر خطأ. الحزمة المدمجة مش بتتحذف (مش
  /// بتاعة المستخدم)، فمفيش زرار حذف ليها.
  Future<void> _removePack(StickerPack pack) async {
    if (_removing != null) return;
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف الحزمة؟'),
        content: Text(
          '«${pack.name}» هتتشال من ملصقاتك. الملصقات اللي بعتها قبل كده في '
          'المحادثات هتفضل زي ما هي.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          // زرار هدّام زي باقي ديالوجات الحذف في التطبيق (لون ووزن مختلفين
          // عن «إلغاء» عشان الإيد ما تزلّش).
          destructiveTextButton(
            context,
            label: 'حذف',
            onPressed: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _removing = pack.id;
      _error = null;
    });
    try {
      await widget.store.removePack(pack.id);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _removing = null;
        _error = 'مش قادرين نحذف الحزمة دلوقتي — جرّب تاني.';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _removing = null;
      _error = null;
      final rest = <StickerPack>[
        for (final item in _packs ?? const <StickerPack>[])
          if (item.id != pack.id) item,
      ];
      _packs = rest;
      // التاب بيرجع لأول حزمة بعد الحذف، فمهما كان الفهرس القديم مش
      // بيبقى بره المدى (آخر حزمة اتشالت = RangeError من غير السطر ده).
      _tab = 0;
    });
  }

  Widget _header() {
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
          context.spacing.lg, context.spacing.sm, context.spacing.sm, Space.u0),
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
      child: Container(
        decoration: BoxDecoration(
          color: context.colors.card,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(Radii.r24),
          ),
          border: Border(
            top: BorderSide(
              color: context.colors.accentGoldBorder,
              width: context.sizes.borderWidth,
            ),
          ),
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
            child: SizedBox(
              height: MediaQuery.sizeOf(context).height * 0.45,
              child: Column(
          children: <Widget>[
            _header(),
            if (_error != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: Space.u16,
                  end: Space.u16,
                  bottom: Space.u8,
                ),
                child: Text(
                  _error!,
                  style: context.typography.caption
                      .copyWith(color: context.colors.danger),
                ),
              ),
            Expanded(
              child: packs == null
                  ? const _StickerSkeletonGrid()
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
                                  itemBuilder: (context, index) {
                                    final pack = packs[index];
                                    final removable =
                                        pack.id != BuiltinStickers.packId;
                                    final selected = _tab == index;
                                    final chip = ChoiceChip(
                                      // labelSmall لونه لون نص الشارة
                                      // (unreadBadgeText) يعني أبيض على
                                      // شيب أبيض: اسم الحزمة كان بيختفي
                                      // في الوضع النهاري. بنختار اللون حسب
                                      // حالة الشيب بدل ما نسيبه للتوكن ده.
                                      // الاسم ممكن يوصل ٦٠ حرف، فبنحدّد
                                      // أقصى عرض للشيب ونقصّ بـellipsis
                                      // بدل ما الشيب يطلع برّه الشاشة
                                      // على ٣٢٠.
                                      label: ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth:
                                              MediaQuery.sizeOf(context)
                                                      .width *
                                                  0.5,
                                        ),
                                        child: Text(
                                          pack.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: context.texts.labelSmall!
                                              .copyWith(
                                            color: selected
                                                ? context.colors.onPrimary
                                                : context
                                                    .colors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      selected: selected,
                                      onSelected: (_) =>
                                          setState(() => _tab = index),
                                    );
                                    return Padding(
                                      padding:
                                          EdgeInsets.all(context.spacing.xs),
                                      child: removable
                                          // الحذف مش في وش المستخدم عشان
                                          // ما يمسحش حزمة بالغلط: ضغط مطوّل
                                          // على تاب الحزمة، وبعده تأكيد.
                                          ? Tooltip(
                                              message:
                                                  'اضغط مطوّل لحذف الحزمة',
                                              child: GestureDetector(
                                                onLongPress: () =>
                                                    _removePack(pack),
                                                child: chip,
                                              ),
                                            )
                                          : chip,
                                    );
                                  },
                                ),
                              ),
                            Expanded(
                              child: GridView.builder(
                                padding: const EdgeInsets.all(Space.u12),
                                // حد أقصى لعرض الخانة: على شاشة عريضة
                                // (أو شيت بقى scroll-controlled) الأربع
                                // خانات كانوا بيتوسّعوا لـ٣٥٠ بكسل للملصق.
                                gridDelegate:
                                    const SliverGridDelegateWithMaxCrossAxisExtent(
                                  maxCrossAxisExtent: Sizes.stickerTileMin,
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
                                    borderRadius:
                                        BorderRadius.circular(Radii.r12),
                                    overlayColor: WidgetStatePropertyAll<Color>(
                                      context.colors.pressedOverlay,
                                    ),
                                    child: RepaintBoundary(
                                      child: sticker.path.startsWith('assets/')
                                          ? Image.asset(
                                              sticker.path,
                                              semanticLabel: 'ملصق',
                                              width: Sizes.stickerTileMin -
                                                  Space.u16,
                                              height: Sizes.stickerTileMin -
                                                  Space.u16,
                                              fit: BoxFit.contain,
                                            )
                                          : CachedMediaImage(
                                        path: sticker.path,
                                        semanticLabel: 'ملصق',
                                        bucket: StickerImportService.bucket,
                                        width: Sizes.stickerTileMin - Space.u16,
                                        height: Sizes.stickerTileMin - Space.u16,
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
          ),
        ),
      ),
    );
  }
}

