import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/builtin_stickers.dart';
import '../../data/recent_stickers_store.dart';
import '../../data/sticker_import_service.dart';
import '../../data/sticker_store.dart';
import '../../design/app_motion.dart';
import '../../design/widgets/rs_bottom_sheet_frame.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../design/widgets/app_empty_state.dart';
import '../settings/settings_widgets.dart';
import 'cached_media_image.dart';
import 'sticker_import_sheet.dart';
import 'stickers/sticker_edit_screen.dart';
import 'stickers/sticker_pack_picker_sheet.dart';
import 'stickers/sticker_reorder_screen.dart';
import 'widgets/message_actions_overlay.dart';
import 'sticker_long_press_sheet.dart';
import 'sticker_pack_preview_screen.dart';
import '../../theme/tokens.dart';
import 'sticker_keywords.dart';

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

/// أرقام لوحة الملصقات — من layouts الـAPK.
///
/// - ارتفاع اللوحة: `emoji_view` في
///   `res/layout/APKTOOL_RENAMED_0x7f0e085f.xml` → `230dp` (ثابت). كان
///   عندنا ٤٥٪ من ارتفاع الشاشة، يعني ٤١٢dp على موبايل ٩١٥ — لوحة قد
///   الشاشة تقريبًا بدل لوحة قصيرة فوق الكيبورد.
/// - شريط التابات/الفوتر: `footer_toolbar_cont` في نفس الـlayout →
///   `44dp` (`0x7f070d6e`)، وعرض تاب الأيقونة `40dp` (`0x7f0713ba`)
///   بفاصل `6dp` (`0x7f071411`) بين التابات.
abstract final class StickerPanelMetrics {
  /// مساحة الملصقات في الـAPK: `emoji_view` = 230dp. بقت **الحد الأدنى**
  /// للوحة، لأن الهيدر بقى صفّين (عنوان + بحث) بدل صف واحد مزنوق.
  static const double panelHeight = 230;
  static const double tabsBarHeight = 44;

  /// صف العنوان والوصف + صف البحث. الصفّين مع بعض هو اللي بيمنع تداخل
  /// «الملصقات» مع «Fluent Emoji» ومع زرار الاستيراد على 320.
  static const double headerRowHeight = 44;
  static const double searchRowHeight = 44;
  static const double tabWidth = 40;
  static const double tabGap = Space.u6;

  /// حشوة شبكة الملصقات والفاصل بين البلاطات — نفس أرقام `GridView` تحت.
  static const double gridPadding = Space.u12;
  static const double gridGap = Space.u8;

  /// أربع أعمدة زي فريم `g_296`، وصفّين كاملين ظاهرين: الصف الناقص تحت
  /// شريط التابات هو اللي المستخدم شافه «متقطع».
  static const int gridColumns = 4;
  static const int gridRows = 2;

  /// ارتفاع اللوحة لعرض معيّن: هيدر (صفّين) + شبكة فيها [gridRows] صفوف
  /// كاملة + شريط التابات.
  static double panelHeightFor(double width) {
    final double usable =
        width - (gridPadding * 2) - (gridGap * (gridColumns - 1));
    final double tile = usable / gridColumns;
    final double grid = (gridPadding * 2) +
        (tile * gridRows) +
        (gridGap * (gridRows - 1));
    final double total =
        headerRowHeight + searchRowHeight + grid + tabsBarHeight;
    // ما ينزلش تحت رقم الـAPK.
    return total < panelHeight ? panelHeight : total;
  }
}

/// شيت اختيار الملصقات: المفضلة، والأخيرة، والحزمة المدمجة، وبعدها باكتات
/// المستخدم المثبتة.
///
/// الحزمة المدمجة (Fluent) بتتقرا من أصول التطبيق — مفيش شبكة ومفيش
/// تسجيل دخول — وبتتحط أول تاب حزمة دايماً، فالشيت مش بيفضل فاضي لأي مستخدم
/// جديد ولا على الويب. باكتات السيرفر من جداول patch_023 بتتحط بعدها،
/// وزرار الاستيراد بيفضل ظاهر عشان المستخدم يضيف اللي عنده.
class StickerPickerSheet extends StatefulWidget {
  const StickerPickerSheet({
    super.key,
    required this.store,
    this.importService,
    this.recentStore,
  });

  final StickerStore store;

  /// اختياري: الاختبارات بتعدّي واحد وهمي، والشاشة بتعمل واحد بنفسها.
  final StickerImportService? importService;

  /// اختياري برضه: الاختبارات بتعدّي مخزن محلي جاهز بدل SharedPreferences.
  final RecentStickersStore? recentStore;

  @override
  State<StickerPickerSheet> createState() => _StickerPickerSheetState();
}

class _StickerPickerSheetState extends State<StickerPickerSheet> {
  /// تابين مش بتوع حزم: قيمتهم سالبة عشان ما تتعارضش مع فهرس الحزمة.
  static const int _favoritesTab = -1;
  static const int _recentsTab = -2;

  List<StickerPack>? _packs;
  int _tab = 0;
  bool _importing = false;

  /// فشل قراءة الباكتات: بيتعرض سطر أحمر تحت الشبكة بدل شيت فاضي ساكت.
  String? _error;

  /// بحث محلي في الملصقات المحمّلة: بيطابق إيموجي الملصق أو اسم حزمته.
  StickerKeywords? _arKeywords;
  String _query = '';
  final TextEditingController _searchController = TextEditingController();

  /// الحزمة اللي بيتنفذ عليها الحذف دلوقتي — بتمنع ضغطة تانية وقت النداء.
  String? _removing;

  /// مفضلة المستخدم من السيرفر، بترتيب الإضافة (الأحدث الأول).
  List<String> _favoriteIds = <String>[];

  /// آخر الملصقات من الجهاز نفسه — بترسم من غير شبكة.
  List<StickerItem> _recentItems = const <StickerItem>[];

  /// منع ضغطتين متتاليتين على نفس الحزمة أثناء نداء الترتيب.
  bool _reordering = false;

  /// إمكانيات patch_140 (إضافة لحزمة / تعديل ملصق) كما يقراها السيرفر.
  ///
  /// الافتراضي «مفيش»: البنود ما بتظهرش لحد ما السيرفر يقول إنها موجودة.
  /// الشيت بيشتغل عادي قبل الباتش — بنقص صفّين بس، مش شاشة.
  StickerCapabilities _caps = StickerCapabilities.none;

  late final RecentStickersStore _recents =
      widget.recentStore ?? RecentStickersStore();

  @override
  void initState() {
    super.initState();
    // ملف كلمات البحث العربي بيتحمّل مرة واحدة أول ما الشيت يفتح.
    unawaited(() async {
      try {
        final value = await StickerKeywords.load();
        if (mounted) setState(() => _arKeywords = value);
      } catch (_) {
        // الملف مش موجود أو تالف: البحث العربي بيتعطّل بس، وباقي البحث
        // (اسم الملصق/الإيموجي/اسم الحزمة) شغال زي ما هو.
      }
    }());
    _load();
    _loadPersonal();
    _loadCapabilities();
  }

  /// بنسأل مرة واحدة عند فتح الشيت. أي فشل (الباتش مش مطبَّق، مفيش نت)
  /// معناه مفيش إمكانيات، والبنود بتفضل مخفية.
  Future<void> _loadCapabilities() async {
    StickerCapabilities caps;
    try {
      caps = await widget.store.stickerCapabilities();
    } catch (_) {
      caps = StickerCapabilities.none;
    }
    if (!mounted) return;
    setState(() => _caps = caps);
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

  /// الأخيرة محلية فبتظهر فورًا؛ المفضلة محتاجة نت، ولو فشلت الشيت بيفضل
  /// شغال بالحزم والأخيرة بدل ما يعلّق على تاب واحد.
  Future<void> _loadPersonal() async {
    try {
      final recents = await _recents.load();
      if (!mounted) return;
      setState(() => _recentItems = recents);
    } catch (_) {
      // مفيش حاجة نعملها: تاب الأخيرة بيفضل فاضي وده مش خطأ بيمنع الاختيار.
    }

    try {
      final favorites = await widget.store.favoriteStickerIds();
      if (!mounted) return;
      setState(() => _favoriteIds = favorites);
    } catch (_) {
      // المستخدم مش مسجّل دخول أو النت قطع: النجمة مش هتشتغل، بس الشيت شغال.
    }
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

  /// استيراد حزمة واتساب (`.wastickers`) من ملف على الجهاز.
  Future<void> _importWastickers() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final added = await startWastickersImportFromDevice(context);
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

  /// اختيار ملصق: الشيت بيقفل فورًا بالملصق، والتسجيل في الأخيرة بيحصل
  /// بعده. الإرسال مش مستني أي قرص/تخزين، ولو التخزين فشل الملصق بيتبعت
  /// عادي — الأخيرة رفاهية مش شرط.
  Future<void> _pick(StickerItem sticker) async {
    Navigator.of(context).pop(sticker);
    try {
      final updated = await _recents.record(sticker);
      if (!mounted) return;
      setState(() => _recentItems = updated);
    } catch (_) {
      // متعمّد: الشيت مش هيقف عشان قايمة الأخيرة.
    }
  }

  /// نجمة المفضلة: تحديث فوري في الواجهة، ولو النداء فشل بنرجّع الحالة.
  Future<void> _toggleFavorite(StickerItem sticker) async {
    final wasFavorite = _favoriteIds.contains(sticker.id);
    final previous = List<String>.from(_favoriteIds);
    setState(() {
      if (wasFavorite) {
        _favoriteIds = <String>[
          for (final id in _favoriteIds)
            if (id != sticker.id) id,
        ];
      } else {
        _favoriteIds = <String>[sticker.id, ..._favoriteIds];
      }
    });

    try {
      await widget.store.toggleFavorite(sticker.id, isFavorite: wasFavorite);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _favoriteIds = previous;
        _error = wasFavorite
            ? 'مش قادر أشيل الملصق من المفضلة — جرّب تاني.'
            : 'مش قادر أضيف الملصق للمفضلة — جرّب تاني.';
      });
    }
  }

  /// الحزمة المدمجة مش في user_sticker_packs، فترتيبها ثابت في الأول.
  int _firstServerIndex(List<StickerPack> packs) {
    final first = packs.indexWhere((p) => p.id != BuiltinStickers.packId);
    return first < 0 ? packs.length : first;
  }

  // ignore: unused_element
  int _serverPackCount(List<StickerPack> packs) {
    return packs.where((p) => p.id != BuiltinStickers.packId).length;
  }

  /// تحريك حزمة خطوة واحدة. الترتيب بيتحفظ بـ RPC بيكتب صفوف المستخدم
  /// الحالي بس؛ ولو فشل بنرجّع الترتيب القديم عشان الشاشة ما تكذبش على
  /// المستخدم بترتيب مش محفوظ.
  // ignore: unused_element
  Future<void> _movePack(List<StickerPack> packs, int index, int delta) async {
    if (_reordering || _removing != null) return;
    final target = index + delta;
    final first = _firstServerIndex(packs);
    if (index < first || target < first || target >= packs.length) return;

    final previous = List<StickerPack>.from(packs);
    setState(() {
      _reordering = true;
      final moved = _packs!.removeAt(index);
      _packs!.insert(target, moved);
      _tab = target;
      _error = null;
    });

    try {
      await widget.store.reorderInstalledPacks(<String>[
        for (final pack in _packs!)
          if (pack.id != BuiltinStickers.packId) pack.id,
      ]);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _packs = previous;
        _tab = index;
        _error = 'مش قادر أحفظ الترتيب الجديد — جرّب تاني.';
      });
    } finally {
      if (mounted) setState(() => _reordering = false);
    }
  }

  /// عناصر التاب الحالي. المفضلة بتتحوّل لملصقات من الحزم المحمّلة، فأي
  /// ملصق حزمته اتشالت مش هيبان (والصف بيفضل في الجدول لو رجعت).
  List<StickerItem> _itemsForTab(List<StickerPack> packs) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return _itemsForTabUnfiltered(packs);
    // البحث **في كل الحزم** مش في التاب المفتوح بس، وبيدوّر في اسم الملصق
    // كمان مش في الإيموجي واسم الحزمة بس.
    //
    // قبل كده: كان بيفلتر التاب الحالي بس، وبالمطابقة على `emojis` (فاضي
    // في الحزمة المدمجة كلها) أو اسم الحزمة. فالمستخدم بيكتب اسم ملصق →
    // الشبكة فاضية → الحالة الفاضية بتقول «لسه مفيش ملصقات أخيرة»،
    // والنتايج مابتتغيّرش. (اتشافت في الفحص: بحث الملصقات مش بيفلتر.)
    final packNameOf = <String, String>{
      for (final pack in packs)
        for (final sticker in pack.stickers) sticker.id: pack.name.toLowerCase(),
    };
    final byId = <String, StickerItem>{
      for (final pack in packs)
        for (final sticker in pack.stickers) sticker.id: sticker,
    };
    // الترتيب: الأخيرة، وبعدها المفضلة، وبعدها كل الحزم — والأحدث أولًا
    // بمعنى إن اللي المستخدم شافه قبل كده يطلع قبل الغريب.
    final ordered = <StickerItem>[
      ..._recentItems,
      for (final id in _favoriteIds)
        if (byId[id] != null) byId[id]!,
      for (final pack in packs) ...pack.stickers,
    ];
    final seen = <String>{};
    return <StickerItem>[
      for (final sticker in ordered)
        if (seen.add(sticker.id) &&
            (sticker.id.toLowerCase().contains(query) ||
                sticker.emojis.toLowerCase().contains(query) ||
                (packNameOf[sticker.id] ?? '').contains(query) ||
                // العربي: أسماء الملفات إنجليزي، فالكلمات العربية بتيجي
                // من ملف البيانات ومطابقة الجذور.
                (_arKeywords?.matches(sticker.id, _query) ?? false)))
          sticker,
    ];
  }

  List<StickerItem> _itemsForTabUnfiltered(List<StickerPack> packs) {
    if (_tab == _recentsTab) return _recentItems;
    if (_tab == _favoritesTab) {
      final byId = <String, StickerItem>{
        for (final pack in packs)
          for (final sticker in pack.stickers) sticker.id: sticker,
      };
      return <StickerItem>[
        for (final id in _favoriteIds)
          if (byId[id] != null) byId[id]!,
      ];
    }
    if (_tab < 0 || _tab >= packs.length) return const <StickerItem>[];
    return packs[_tab].stickers;
  }

  Widget _emptyState() {
    // بحث مفيش عليه نتايج ≠ تاب فاضي. الرسالة لازم تقول للمستخدم إن
    // البحث هو اللي مالقاش، مش إنه لسه مابعتش ملصقات.
    final query = _query.trim();
    if (query.isNotEmpty) {
      return AppEmptyState(
        icon: Icons.search_off,
        title: 'مفيش نتايج لـ«$query»',
        description: 'جرّب كلمة تانية — البحث بيطابق اسم الملصق أو الإيموجي '
            'بتاعه أو اسم حزمته.',
      );
    }
    if (_tab == _favoritesTab) {
      return const AppEmptyState(
        icon: Icons.star_border,
        title: 'مفيش ملصقات في المفضلة',
        description: 'دوس على النجمة اللي فوق أي ملصق عشان تلاقيه هنا بسرعة.',
      );
    }
    return const AppEmptyState(
      icon: Icons.history,
      title: 'لسه مفيش ملصقات أخيرة',
      description: 'أول ملصق تبعته هيظهر هنا عشان ترجع له بضغطة.',
    );
  }

  /// الحزمة المعروضة دلوقتي (تاب حزمة، مش المفضلة/الأخيرة).
  StickerPack? _currentPack() {
    final packs = _packs;
    final tab = _tab;
    if (packs == null || tab < 0 || tab >= packs.length) return null;
    return packs[tab];
  }

  /// زرار «ترتيب الملصقات» في هيدر الحزمة: لصاحب الحزمة، ولو السيرفر عنده
  /// دالة الترتيب. غير كده مش بيرسم خالص.
  Widget? _reorderAction() {
    final pack = _currentPack();
    if (pack == null) return null;
    if (pack.id == BuiltinStickers.packId) return null;
    if (!_caps.reorderStickers) return null;
    final me = widget.store.currentUserId;
    if (pack.ownerId != null && pack.ownerId != me) return null;
    return IconButton(
      key: const ValueKey<String>('sticker_pack_reorder_button'),
      tooltip: 'ترتيب ملصقات الحزمة',
      onPressed: () => _reorderStickers(pack),
      icon: const Icon(Icons.swap_vert, size: Sizes.iconSm),
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _header() {
    final Widget? reorder = _reorderAction();
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
          context.spacing.lg, context.spacing.sm, context.spacing.sm, Space.u0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          // صف ١: العنوان والوصف (فوق بعض، مش ملزوقين على سطر واحد)،
          // وزرار الاستيراد والإغلاق.
          SizedBox(
            height: StickerPanelMetrics.headerRowHeight,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        'الملصقات',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.labelMedium!,
                      ),
                      Text(
                        // نسب الترخيص: الحزمة المدمجة من Microsoft Fluent
                        // Emoji (MIT).
                        'Fluent Emoji · MIT',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.texts.labelSmall!
                            .copyWith(color: context.colors.textSecondary),
                      ),
                    ],
                  ),
                ),
                if (reorder != null) reorder,
                TextButton.icon(
                  key: const ValueKey<String>('sticker_import_button'),
                  onPressed: _importing ? null : _import,
                  icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                  label: const Text('استيراد'),
                ),
                IconButton(
                  key: const ValueKey<String>('sticker_panel_close'),
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close, size: Sizes.iconSm),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
          // صف ٢: خانة بحث حقيقية (مش أيقونة) + حزمة واتساب.
          SizedBox(
            height: StickerPanelMetrics.searchRowHeight,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    key: const ValueKey<String>('sticker_search_field'),
                    controller: _searchController,
                    onChanged: (value) => setState(() => _query = value),
                    style: context.typography.body.copyWith(
                      fontSize: TypeSizes.s14,
                      color: context.colors.textPrimary,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'بحث في الملصقات',
                      prefixIcon: const Icon(Icons.search, size: Sizes.iconSm),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'قفل البحث',
                              icon: const Icon(Icons.close, size: Sizes.iconSm),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _query = '');
                              },
                            ),
                    ),
                  ),
                ),
                // حزمة واتساب: زرار أيقونة لوحده (من غير نص) عشان الصف ما
                // يفيضش على ٣٢٠ بكسل مع تكبير النص، والتلميح بيقول اسمه.
                IconButton(
                  onPressed: _importing ? null : _importWastickers,
                  tooltip: 'حزمة واتساب (.wastickers)',
                  icon: const Icon(Icons.folder_zip_outlined, size: Sizes.iconSm),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// شيب واحد في الشريط العلوي.
  ///
  /// labelSmall لونه لون نص الشارة (unreadBadgeText) يعني أبيض على شيب
  /// أبيض، فبنختار اللون حسب حالة الشيب بدل ما نسيبه للتوكن ده.
  // ignore: unused_element
  Widget _chip(String label, {required bool selected, required VoidCallback onTap}) {
    return ChoiceChip(
      // الاسم ممكن يوصل ٦٠ حرف، فبنحدّد أقصى عرض للشيب ونقصّ بـellipsis
      // بدل ما الشيب يطلع برّه الشاشة على ٣٢٠.
      label: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.5,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.labelSmall!.copyWith(
            color:
                selected ? context.colors.onPrimary : context.colors.textSecondary,
          ),
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }

  /// شريط التابات: المفضلة، الأخيرة، وبعدهم الحزم.
  ///
  /// على تاب الحزمة فيه حاجتين زيادة: ضغط مطوّل = حذف الحزمة (من patch_123)،
  /// وأسهم ترتيب بتظهر للحزمة المختارة بس عشان الشريط يفضل هادي. الحزمة
  /// المدمجة مش بتتحذف ومش بتتحرك (مش في user_sticker_packs).
  /// شريط الحزم تحت اللوحة (فريم `g_296`): أيقونة كل حزمة بدل الشيباب،
  /// وفي آخر الشريط نجمة المفضلة وأيقونة الأخيرة.
  Widget _tabsBar(List<StickerPack> packs) {
    return Container(
      key: const ValueKey<String>('sticker_tabs_bar'),
      height: StickerPanelMetrics.tabsBarHeight,
      // خلفية صريحة + حد علوي: الفصل البصري بين الشبكة والشريط، وأي
      // رسم بيطلع من الشبكة بيتغطى بدل ما يتداخل مع التابات.
      decoration: BoxDecoration(
        color: context.colors.card,
        border: Border(
          top: BorderSide(color: context.colors.border, width: 1),
        ),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(horizontal: context.spacing.md),
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < packs.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: Space.u2,
                        vertical: Space.u2,
                      ),
                      child: _packIcon(packs[i], i),
                    ),
                ],
              ),
            ),
          ),
          _stripIcon(
            key: const ValueKey<String>('sticker_tab_emoji'),
            icon: Icons.emoji_emotions_outlined,
            tooltip: 'إيموجي',
            selected: false,
            onTap: _pickEmoji,
          ),
          _stripIcon(
            key: const ValueKey<String>('sticker_tab_recents'),
            icon: Icons.history,
            tooltip: 'الأخيرة',
            selected: _tab == _recentsTab,
            onTap: () => setState(() => _tab = _recentsTab),
          ),
          _stripIcon(
            key: const ValueKey<String>('sticker_tab_manage'),
            icon: Icons.settings_outlined,
            tooltip: 'إدارة',
            selected: false,
            onTap: _openManage,
          ),
          _stripIcon(
            key: const ValueKey<String>('sticker_tab_favorites'),
            icon: Icons.star_border,
            selectedIcon: Icons.star,
            tooltip: 'المفضلة',
            selected: _tab == _favoritesTab,
            onTap: () => setState(() => _tab = _favoritesTab),
          ),
        ],
      ),
    );
  }

  /// أيقونة حزمة في الشريط: صورة الـtray، ولو مش موجودة أول ملصق فيها.
  Widget _packIcon(StickerPack pack, int index) {
    final selected = _tab == index;
    final imagePath = pack.trayPath ??
        (pack.stickers.isNotEmpty ? pack.stickers.first.path : null);
    final tap = InkWell(
      onTap: () => setState(() {
        _tab = index;
        _query = '';
        _searchController.clear();
      }),
      borderRadius: BorderRadius.circular(Radii.r8),
      child: Container(
        key: ValueKey<String>('pack_tab_${pack.id}'),
        width: StickerPanelMetrics.tabWidth,
        height: StickerPanelMetrics.tabWidth,
        decoration: BoxDecoration(
          color: context.colors.selectedRowBg,
          borderRadius: BorderRadius.circular(Radii.r8),
          border: selected
              ? Border.all(color: context.colors.primary, width: 2)
              : null,
        ),
        clipBehavior: Clip.antiAlias,
        child: imagePath == null
            ? Icon(
                Icons.emoji_emotions_outlined,
                size: Sizes.iconMd,
                color: context.colors.textSecondary,
              )
            : imagePath.startsWith('assets/')
                ? Image.asset(imagePath, fit: BoxFit.cover)
                : CachedMediaImage(
                    path: imagePath,
                    bucket: StickerImportService.bucket,
                    fit: BoxFit.cover,
                    alwaysLoad: true,
                    errorWidget: Icon(
                      Icons.emoji_emotions_outlined,
                      size: Sizes.iconMd,
                      color: context.colors.textSecondary,
                    ),
                  ),
      ),
    );
    // الحذف مش في وش المستخدم: ضغط مطوّل على أيقونة الحزمة، وبعده
    // تأكيد. الحزمة المدمجة مش بتتحذف.
    return Tooltip(
      message: pack.name,
      child: pack.id == BuiltinStickers.packId
          ? tap
          : GestureDetector(
              onLongPress: _removing == null ? () => _removePack(pack) : null,
              child: tap,
            ),
    );
  }

  /// أيقونة صغيرة في آخر الشريط (المفضلة/الأخيرة).
  Widget _stripIcon({
    required Key key,
    required IconData icon,
    required String tooltip,
    required bool selected,
    required VoidCallback onTap,
    IconData? selectedIcon,
  }) {
    return IconButton(
      key: key,
      tooltip: tooltip,
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
      icon: Icon(
        selected ? (selectedIcon ?? icon) : icon,
        size: Sizes.iconMd,
        color: selected ? context.colors.primary : context.colors.textSecondary,
      ),
    );
  }

  /// تاب «إيموجي»: بيفتح منتقي الإيموجي اللي في التطبيق، والاختيار
  /// بيرجع للمحادثة كإيموجي (مش ملصق) وبيتحط في مربع الكتابة.
  Future<void> _pickEmoji() async {
    final emoji = await showReactionEmojiPicker(context);
    if (emoji == null || !mounted) return;
    Navigator.of(context).pop(emoji);
  }

  /// تاب «إدارة» (فريم `g_296`): كل الحزم بعدد ملصقاتها، حذف الحزم
  /// اللي من عندنا، وزرارَي الاستيراد. كل صف بيعمل حاجة فعلية.
  Future<void> _openManage() async {
    final packs = _packs ?? const <StickerPack>[];
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      scrollBody: false,
      // الإطار الموحّد بدل SafeArea عريانة: بيبعد الشيت عن الكيبورد
      // (viewInsets) وبيدي نفس السطح والاستدارة والحرف بتاع باقي الشيتات.
      builder: (sheetContext) => RsBottomSheetFrame(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              child: Row(
                children: <Widget>[
                  Text(
                    'إدارة الملصقات',
                    style: sheetContext.typography.listTitle.copyWith(
                      fontSize: TypeSizes.s16,
                      color: sheetContext.colors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_import());
                    },
                    icon: const Icon(Icons.add_photo_alternate_outlined,
                        size: Sizes.iconSm),
                    label: const Text('استيراد'),
                  ),
                  IconButton(
                    tooltip: 'حزمة واتساب (.wastickers)',
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_importWastickers());
                    },
                    icon: const Icon(Icons.folder_zip_outlined,
                        size: Sizes.iconSm),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: packs.length,
                itemBuilder: (context, index) {
                  final pack = packs[index];
                  final canDelete = pack.id != BuiltinStickers.packId;
                  return ListTile(
                    key: ValueKey<String>('manage_pack_${pack.id}'),
                    leading: Icon(
                      Icons.emoji_emotions_outlined,
                      size: Sizes.iconMd,
                      color: sheetContext.colors.textSecondary,
                    ),
                    title: Text(pack.name),
                    subtitle: Text('${pack.stickers.length} ملصق'),
                    trailing: canDelete
                        ? IconButton(
                            tooltip: 'حذف الحزمة',
                            icon: const Icon(Icons.delete_outline,
                                size: Sizes.iconMd),
                            color: sheetContext.colors.danger,
                            onPressed: () async {
                              Navigator.of(sheetContext).pop();
                              await _removePack(pack);
                            },
                          )
                        : null,
                  );
                },
              ),
            ),
            const SizedBox(height: Space.u8),
          ],
        ),
      ),
    );
  }

  /// الحزمة اللي فيها الملصق ده (لو موجودة في القايمة المحمّلة).
  StickerPack? _packFor(StickerItem sticker) {
    for (final pack in _packs ?? const <StickerPack>[]) {
      for (final item in pack.stickers) {
        if (item.id == sticker.id) return pack;
      }
    }
    return null;
  }

  /// شيت الضغط المطوّل: مفضلة، إضافة لحزمة، تعديل، عرض الحزمة، ونقل الحزمة
  /// للأعلى.
  ///
  /// بندي «إضافة إلى حزمة الملصقات» و«تعديل» بيتـرسموا بس لو السيرفر عنده
  /// دالة patch_140 وصلاحية التعديل، وبس للملصقات اللي ليها صف في
  /// `public.stickers` (المدمجة مالهاش).
  Future<void> _openStickerActions(StickerItem sticker) async {
    final pack = _packFor(sticker);
    if (pack == null) return;
    final packs = _packs ?? const <StickerPack>[];
    final index = packs.indexWhere((p) => p.id == pack.id);
    final first = _firstServerIndex(packs);
    final bool onServer = pack.id != BuiltinStickers.packId &&
        !BuiltinStickers.isBuiltinPath(sticker.path);
    await showStickerActions(
      context,
      pack: pack,
      sticker: sticker,
      isFavorite: _favoriteIds.contains(sticker.id),
      canFavorite: !BuiltinStickers.isBuiltinPath(sticker.path),
      canReorder: index > first,
      // الإزالة للحزم اللي من عندنا بس (المدمجة مالها صف في stickers).
      canDelete: onServer,
      // لما القدرات تكون «مش معروفة» (فشل التحقق) بنسيب الأزرار ظاهرة:
      // إخفاؤها كان بيوحي إن الميزة اتشالت. المحاولة نفسها بتروح للسيرفر
      // اللي بيرفض لو مش مسموح، والشيت بيقول السبب.
      canAddToPack: onServer && (_caps.addToPack || !_caps.known),
      canEdit: onServer && (_caps.editSticker || !_caps.known),
      sharedAcrossPacks: _sharedAcrossPacks(pack, sticker),
      onToggleFavorite: () => _toggleFavorite(sticker),
      onOpenPack: () {
        if (!mounted) return;
        Navigator.of(context).push(StickerPackPreviewScreen.route(pack));
      },
      onMoveToTop: () => _movePackToTop(pack),
      onDelete: () => _deleteSticker(pack, sticker),
      onAddToPack: () => _addToPack(pack, sticker),
      onEdit: () => _editSticker(pack, sticker),
    );
  }

  /// هل نفس الملف (نفس المسار) موجود في حزمة تانية كمان؟
  ///
  /// الإضافة لحزمة بتعمل صف جديد بنفس المسار، فالسؤال بيتسأل على المسار مش
  /// على الـid — الصفّين ليهم id مختلف ونفس الملف.
  bool _sharedAcrossPacks(StickerPack pack, StickerItem sticker) {
    for (final StickerPack other in _packs ?? const <StickerPack>[]) {
      if (other.id == pack.id) continue;
      for (final StickerItem item in other.stickers) {
        if (item.path == sticker.path) return true;
      }
    }
    return false;
  }

  /// ترتيب ملصقات الحزمة: شاشة سحب، وبعد الحفظ نداء واحد للسيرفر.
  /// لو النداء فشل، القايمة المحلية بترجع زي ما كانت.
  Future<void> _reorderStickers(StickerPack pack) async {
    if (!mounted) return;
    final List<StickerItem>? ordered = await showStickerReorderScreen(
      context,
      pack: pack,
    );
    if (ordered == null || !mounted) return;

    final bool changed = ordered.length != pack.stickers.length ||
        <int>[
          for (var i = 0; i < ordered.length; i++)
            if (ordered[i].id != pack.stickers[i].id) i,
        ].isNotEmpty;
    if (!changed) return;

    try {
      await widget.store.reorderPackStickers(
        packId: pack.id,
        orderedStickerIds: <String>[for (final s in ordered) s.id],
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أحفظ ترتيب الملصقات — جرّب تاني.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _packs = <StickerPack>[
        for (final StickerPack item in _packs ?? const <StickerPack>[])
          if (item.id != pack.id)
            item
          else
            StickerPack(
              id: item.id,
              name: item.name,
              trayPath: item.trayPath,
              ownerId: item.ownerId,
              stickers: ordered,
            ),
      ];
    });
  }

  /// الحزم اللي ينفع الملصق يتضاف ليها: حزم السيرفر اللي **أملكها**، من غير
  /// الحزمة اللي الملصق فيها أصلاً.
  ///
  /// المالك مش معروف للحزم المدمجة ولا للقايمة اللي جاية من سيرفر أقدم،
  /// فبنسيبها تظهر والسيرفر هو اللي بيرفض في الآخر (رسالة واضحة للمستخدم).
  List<StickerPack> _addTargets(StickerPack source) {
    final String? me = widget.store.currentUserId;
    return <StickerPack>[
      for (final StickerPack pack in _packs ?? const <StickerPack>[])
        if (pack.id != source.id && pack.id != BuiltinStickers.packId)
          if (me == null || pack.ownerId == null || pack.ownerId == me) pack,
    ];
  }

  /// إضافة الملصق لحزمة تانية (نفس الملف، صف جديد).
  ///
  /// بعد النجاح بنحدّث القايمة المحلية على طول بالـid اللي رجع من السيرفر،
  /// فالملصق بيبان في الحزمة التانية من غير ما نعيد قراءة كل حاجة.
  Future<void> _addToPack(StickerPack from, StickerItem sticker) async {
    if (!mounted) return;
    final StickerPack? target = await showStickerPackTargetSheet(
      context,
      packs: _addTargets(from),
    );
    if (target == null || !mounted) return;

    final String id;
    try {
      id = await widget.store.addStickerToPack(
        stickerId: sticker.id,
        packId: target.id,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error =
          'مش قادر أضيف الملصق للحزمة دي — الحزمة لازم تكون بتاعتك.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _packs = <StickerPack>[
        for (final StickerPack item in _packs ?? const <StickerPack>[])
          if (item.id != target.id)
            item
          else if (item.stickers.any((s) => s.path == sticker.path))
            item
          else
            StickerPack(
              id: item.id,
              name: item.name,
              trayPath: item.trayPath,
              ownerId: item.ownerId,
              stickers: <StickerItem>[
                ...item.stickers,
                StickerItem(
                  id: id,
                  path: sticker.path,
                  emojis: sticker.emojis,
                ),
              ],
            ),
      ];
    });
  }

  /// تعديل إيموجي/وسوم ملصق. الصورة ما بتتغيّرش.
  ///
  /// المدى بيتحدد بالسيرفر: مع patch_148 النص بيتكتب على كل صفوف نفس الملف
  /// في حزمي (الإيموجي صفة الملف)، وقبل كده على صف الحزمة دي بس — والشاشة
  /// بتقول للمستخدم أي واحد فيهم بيحصل.
  Future<void> _editSticker(StickerPack pack, StickerItem sticker) async {
    if (!mounted) return;
    final bool everywhere = _caps.editAllPacks;
    final String? emojis = await showStickerEditScreen(
      context,
      sticker: sticker,
      scopeNote: everywhere
          ? 'التعديل بيمشي على الملصق في كل حزمك.'
          : 'التعديل بيمشي على الملصق في الحزمة دي بس.',
    );
    if (emojis == null || !mounted) return;
    if (emojis == sticker.emojis) return;

    try {
      if (everywhere) {
        await widget.store.setStickerEmojisEverywhere(
          stickerId: sticker.id,
          emojis: emojis,
        );
      } else {
        await widget.store.updateStickerEmojis(
          stickerId: sticker.id,
          emojis: emojis,
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أحفظ تعديل الملصق — جرّب تاني.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _packs = <StickerPack>[
        for (final StickerPack item in _packs ?? const <StickerPack>[])
          if (!everywhere && item.id != pack.id)
            item
          else
            StickerPack(
              id: item.id,
              name: item.name,
              trayPath: item.trayPath,
              ownerId: item.ownerId,
              stickers: <StickerItem>[
                for (final StickerItem s in item.stickers)
                  if (!everywhere && s.id != sticker.id)
                    s
                  else if (everywhere && s.path != sticker.path)
                    s
                  else
                    StickerItem(id: s.id, path: s.path, emojis: emojis),
              ],
            ),
      ];
    });
  }

  /// حذف ملصق واحد: بينادي السيرفر، وبعد النجاح بيشيله من القايمة
  /// المحلية. لو فشل بنقول للمستخدم ومفيش حاجة بتتشال من الشاشة.
  Future<void> _deleteSticker(StickerPack pack, StickerItem sticker) async {
    try {
      await widget.store.deleteSticker(sticker.id);
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'مش قادر أشيل الملصق دلوقتي — جرّب تاني.');
      return;
    }
    if (!mounted) return;
    setState(() {
      _error = null;
      _packs = <StickerPack>[
        for (final item in _packs ?? const <StickerPack>[])
          if (item.id != pack.id)
            item
          else
            StickerPack(
              id: item.id,
              name: item.name,
              trayPath: item.trayPath,
              ownerId: item.ownerId,
              stickers: <StickerItem>[
                for (final s in item.stickers)
                  if (s.id != sticker.id) s,
              ],
            ),
      ];
    });
  }

  /// نقل حزمة لأول الترتيب — نفس نداء الترتيب بتاع الأسهم، والرجوع لو فشل.
  Future<void> _movePackToTop(StickerPack pack) async {
    final packs = _packs;
    if (packs == null || _reordering || _removing != null) return;
    final from = packs.indexWhere((p) => p.id == pack.id);
    final first = _firstServerIndex(packs);
    if (from < 0 || from == first) return;
    final previous = List<StickerPack>.from(packs);
    setState(() {
      _reordering = true;
      final moved = _packs!.removeAt(from);
      _packs!.insert(first, moved);
      _tab = first;
      _error = null;
    });
    try {
      await widget.store.reorderInstalledPacks(<String>[
        for (final item in _packs!)
          if (item.id != BuiltinStickers.packId) item.id,
      ]);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _packs = previous;
        _tab = from;
        _error = 'مش قادر أحفظ الترتيب الجديد — جرّب تاني.';
      });
    } finally {
      if (mounted) setState(() => _reordering = false);
    }
  }

  /// نجمة المفضلة على البلاطة. الملصقات المدمجة مالهاش صف في public.stickers
  /// فمالهاش نجمة: الجدول بيشترط مفتاح أجنبي على stickers(id).
  Widget _favoriteStar(StickerItem sticker) {
    final isFavorite = _favoriteIds.contains(sticker.id);
    return GestureDetector(
      key: ValueKey<String>('favorite_star_${sticker.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _toggleFavorite(sticker),
      child: Padding(
        padding: const EdgeInsets.all(Space.u4),
        child: Icon(
          isFavorite ? Icons.star : Icons.star_border,
          size: Sizes.iconXs,
          color:
              isFavorite ? context.colors.accentGold : context.colors.textSecondary,
          semanticLabel: isFavorite ? 'شيل من المفضلة' : 'ضيف للمفضلة',
        ),
      ),
    );
  }

  /// بلاطة ملصق.
  ///
  /// [index] و[total] للاسم اللي قارئ الشاشة بيقوله. قبل كده كل بلاطة كانت
  /// بتعلن «ملصق» وبس، فمستخدم قارئ الشاشة كان بيلف على ٤٠ بلاطة كلهم
  /// بنفس الاسم وما يقدرش يعرف هو واقف على أنهي واحد.
  Widget _stickerTile(StickerItem sticker, {int? index, int? total}) {
    final showStar = !BuiltinStickers.isBuiltinPath(sticker.path);
    final String label = index != null && total != null
        ? 'ملصق ${Ar.number(index + 1)} من ${Ar.number(total)}'
        : 'ملصق';
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: InkWell(
            key: ValueKey<String>('sticker_tile_${sticker.id}'),
            onTap: () => _pick(sticker),
            // الضغط المطوّل بيفتح شيت إجراءات الملصق (فريم `g_305`).
            onLongPress: () => _openStickerActions(sticker),
            borderRadius: BorderRadius.circular(Radii.r12),
            overlayColor: WidgetStatePropertyAll<Color>(
              context.colors.pressedOverlay,
            ),
            child: RepaintBoundary(
              child: sticker.path.startsWith('assets/')
                  ? Image.asset(
                      sticker.path,
                      semanticLabel: label,
                      width: Sizes.stickerTileMin - Space.u16,
                      height: Sizes.stickerTileMin - Space.u16,
                      fit: BoxFit.contain,
                    )
                  : CachedMediaImage(
                      path: sticker.path,
                      semanticLabel: label,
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
          ),
        ),
        if (showStar)
          PositionedDirectional(
            top: Space.u0,
            end: Space.u0,
            child: _favoriteStar(sticker),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final packs = _packs;
    return SafeArea(
      top: false,
      // الشيت بارتفاع محتواه (230dp من الـAPK) وملزوق تحت. قبل كده الـAlign
      // كان جوّه الـContainer، فالكونتينر كان بيتمدد لارتفاع الشيت كله
      // ويسيب فراغ كبير فوق العنوان.
      child: Align(
        alignment: Alignment.bottomCenter,
        // من غير heightFactor الـAlign بيتمدد لأقصى ارتفاع مسموح في الشيت
        // (٩٠٪ من الشاشة)، والمحتوى بيقعد في قاعه — فالباقي بيبقى أسود فاضي
        // والضغط «برة» واقع على الشيت نفسه مش على الحاجز.
        heightFactor: 1,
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
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: Layout.maxWidthSheet),
            child: SizedBox(
              key: const ValueKey<String>('sticker_panel'),
              // 230dp من الـAPK، ومحدودة بارتفاع الشاشة عشان الشاشات
              // القصيرة (أفقي/تابلت صغير) ما تتكسرش.
              height: math.min(
                StickerPanelMetrics.panelHeightFor(
                  math.min(
                    MediaQuery.sizeOf(context).width,
                    Layout.maxWidthSheet,
                  ),
                ),
                MediaQuery.sizeOf(context).height * 0.6,
              ),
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
                            : _buildPacksBody(packs),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPacksBody(List<StickerPack> packs) {
    final items = _itemsForTab(packs);
    return Column(
      children: <Widget>[
        // ClipRect حوالين الشبكة: الملصق أو إطار الـfocus كان بيترسم برّه
        // حدود الـExpanded فيطلع فوق شريط التابات اللي تحته.
        Expanded(
          child: ClipRect(
            child: items.isEmpty
              ? _emptyState()
              : GridView.builder(
                  padding: const EdgeInsets.all(Space.u12),
                  // حد أقصى لعرض الخانة: على شاشة عريضة
                  // (أو شيت بقى scroll-controlled) الأربع
                  // خانات كانوا بيتوسّعوا لـ٣٥٠ بكسل للملصق.
                  // ٤ أعمدة زي فريم `g_296`، مش max-extent اللي كان بيطلع
                  // ٥ أعمدة على ٤١٢.
                  gridDelegate:
                      const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: Space.u8,
                    crossAxisSpacing: Space.u8,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) => _stickerTile(
                    items[index],
                    index: index,
                    total: items.length,
                  ),
                ),
          ),
        ),
        // شريط الحزم تحت الشبكة زي الفريم.
        _tabsBar(packs),
      ],
    );
  }
}
