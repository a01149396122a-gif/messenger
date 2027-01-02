import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';

import '../../data/builtin_stickers.dart';
import '../../data/local_sticker_favorites.dart';
import '../../data/media_service.dart';
import '../../data/recent_stickers_store.dart';
import '../../data/sticker_import_service.dart';
import '../../data/sticker_pack_sink.dart';
import '../../data/sticker_store.dart';
import '../../data/wastickers_import_service.dart' show StickerImageConverter;
import '../../data/stickers/local_sticker_packs.dart';
import '../../data/stickers/sticker_repository.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/rs_bottom_sheet_frame.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import 'cached_media_image.dart';
import 'gif_panel.dart';
import 'sticker_editor_screen.dart';
import 'sticker_import_sheet.dart';
import 'sticker_folder_import_screen.dart';
import 'emoji_panel.dart';
import 'sticker_keywords.dart';
import 'sticker_long_press_sheet.dart';
import 'sticker_pack_preview_screen.dart';
import 'stickers/sticker_edit_screen.dart';
import 'stickers/sticker_pack_picker_sheet.dart';
import 'stickers/sticker_reorder_screen.dart';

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
/// - شريط التابات/الفوتر: `footer_toolbar_cont` في `res/ipb.xml` →
///   `44dp`، والمورد `0x7f070d84`.
///
///   المصدر: مراجعة (٢٢٤) عن واتساب أندرويد **2.27.1.71 (270107149)**،
///   منقولة عن صاحبها — **مش متحقق منها عندنا**: مفيش APK ولا ملفات
///   layouts في الشجرة. المعرّفات اللي كانت مكتوبة هنا قبل كده
///   (`0x7f070d6e` وغيره) بتشير لمورد 13dp وlayout تاني في الإصدار ده،
///   فاتشالت.
abstract final class StickerPanelMetrics {
  static const double panelHeight = 230;

  /// لقطة واتساب الحقيقية: 1080×2400 عند DPR 3، ٢٩ ديسمبر ٢٠٢٦.
  static const double headerRowHeight = 40;
  static const double searchRowHeight = 40;
  static const double modePillWidth = 190;
  static const double modePillHeight = 32;
  static const double gridPadding = 4;
  static const double gridGap = 7;
  static const double createTileSize = 52.7;
  static const int gridColumns = 5;
  static const int gridRows = 3;
  static const double tabsBarHeight = 64;
  static const double packIconSize = 28;
  static const double packIconGap = 7;
  static const double packTouchHeight = 48;
  static const double packAddBadgeSize = 16;
  static const double railActionSlot = 32;
  static const Color panelBackground = StickerTokens.panelBackground;
  static const Color selectedModeBackground = StickerTokens.selectedModeBackground;
  static const Color headerMuted = StickerTokens.headerMuted;
  static const Color modeMuted = StickerTokens.modeMuted;
  static const Color modeSelected = StickerTokens.modeSelected;

  static double gridCellSide(double width) {
    final double usable =
        width - (gridPadding * 2) - (gridGap * (gridColumns - 1));
    return math.min(Sizes.stickerDisplaySide, usable / gridColumns);
  }

  static double panelHeightFor(double width) {
    final double tile = gridCellSide(width);
    final double grid =
        (gridPadding * 2) + (tile * gridRows) + (gridGap * (gridRows - 1));
    final double total = headerRowHeight + grid + tabsBarHeight;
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
    this.sink,
    this.ownerId,
    this.imageConverter,
    this.webOverride,
  });

  final StickerStore store;

  /// اختياري: الاختبارات بتعدّي واحد وهمي، والشاشة بتعمل واحد بنفسها.
  final StickerImportService? importService;

  /// اختياري برضه: الاختبارات بتعدّي مخزن محلي جاهز بدل SharedPreferences.
  final RecentStickersStore? recentStore;

  /// اختياري: بتمرّر لمحرّر «إنشاء ملصق» ([StickerEditorScreen]).
  ///
  /// من غيرها المحرّر بيعمل `SupabaseStickerPackSink` بنفسه، فالحفظ من
  /// داخل الشيت كان بيتطلّع للسيرفر الحقيقي ومفيش اختبار يقدر يمشي المسار
  /// كامل. الافتراضي `null` = نفس سلوك الإنتاج بالظبط.
  final StickerPackSink? sink;

  /// صاحب الملصق اللي بيتحفظ (الـuid). زي [sink] بالظبط: `null` = الإنتاج.
  final String? ownerId;

  /// محوّل بديل للاختبارات؛ الإنتاج يستخدم ضاغط WebP الافتراضي.
  final StickerImageConverter? imageConverter;

  /// بديل `kIsWeb` للاختبارات بس.
  ///
  /// `kIsWeb` ثابت على الـVM، ففرع الويب ما بيتغطّاش في `flutter test` من
  /// غيره. المعامل ده **على مستوى الشيت** مش علم ساكن في الكلاس: علم ساكن
  /// بيتسرّب بين الاختبارات (اختبار بيسبه شغال يلوّث اللي بعده)، والقيمة
  /// الافتراضية `null` بترجع لـ`kIsWeb` فكل نداءات الإنتاج زي ما هي.
  @visibleForTesting
  final bool? webOverride;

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

  /// «إنشاء ملصق» شغّال دلوقتي: بتمنع ضغطة تانية على البلاطة وقت منتقي
  /// الصور أو وقت ما محرّر القص مفتوح.
  bool _creating = false;

  /// الشيت شغّال على الويب؟ المحرّر بيفتح ملف محلي (`File`)، فالمسار ده
  /// ما بيشتغلش هناك — فالبلاطة مش بتظهر أصلاً بدل ما تظهر وتفشل.
  bool get _web => widget.webOverride ?? kIsWeb;

  /// فشل قراءة الباكتات: بيتعرض سطر أحمر تحت الشبكة بدل شيت فاضي ساكت.
  String? _error;

  /// بحث محلي في الملصقات المحمّلة: بيطابق إيموجي الملصق أو اسم حزمته.
  StickerKeywords? _arKeywords;
  String _query = '';

  /// البحث مفتوح؟ الأيقونة في صف الكبسولة بتفتح صف البحث وتحل محلها،
  /// زي واتساب — مش صف بحث دايم تحت العنوان.
  bool _searchOpen = false;

  /// الوضع من الكبسولة: ٠ = ملصقات، ١ = إيموجي، ٢ = GIF.
  ///
  /// الإيموجي بقى لوحة جوه نفس الشيت (مش منتقي تفاعل منفصل)، والـGIF
  /// بيتبني **لحظة ما المستخدم يختاره** — عشان فتح اللوحة يفضل من غير أي
  /// طلب شبكة زي ما كان.
  int _mode = 0;
  bool get _emojiMode => _mode == 1;
  bool get _gifMode => _mode == 2;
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

  /// إشعار من الطبقة الأصلية إن حزمة اتضافت أو اتشالت (من نافذة الإضافة
  /// اللي تطبيق الملصقات بيفتحها)، عشان الشيت يحدّث نفسه وهو مفتوح.
  StreamSubscription<void>? _localSub;

  late final RecentStickersStore _recents =
      widget.recentStore ?? RecentStickersStore();

  @override
  void initState() {
    super.initState();
    // فتح لوحة الملصقات يستبدل الكيبورد؛ البحث جوه اللوحة هو اللي يفتحه تاني.
    FocusManager.instance.primaryFocus?.unfocus();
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
    unawaited(_loadCapabilities());
    try {
      _localSub = StickerRepository.instance.onPacksChanged.listen((_) {
        if (mounted) unawaited(_load());
      });
    } catch (_) {
      // القناة غير متاحة على الويب أو البيلدات القديمة: تجاهل بأمان.
    }
  }

  @override
  void dispose() {
    _localSub?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// بنسأل مرة واحدة عند فتح الشيت. أي فشل (الباتش مش مطبَّق، مفيش نت)
  /// معناه مفيش إمكانيات، والبنود بتفضل مخفية.
  Future<void> _loadCapabilities() async {
    StickerCapabilities caps;
    try {
      caps = await widget.store.stickerCapabilities();
    } catch (_) {
      // «مش قادر أتحقق» ≠ «مفيش الميزة». `none` كانت بتخفي «ضيف لحزمة» و«عدّل»
      // لما التحقق يفشل، فالمستخدم يفتكر الميزة اتشالت من التطبيق.
      caps = StickerCapabilities.unknown;
    }
    if (!mounted) return;
    setState(() => _caps = caps);
  }

  /// بتضيف الحزم المستوردة من تطبيقات الملصقات للي معروض، مع بلع أي خطأ
  /// من القناة المحلية حتى لا يتعطل الشيت على الويب أو البيلدات القديمة.
  ///
  /// [openOnLocal]: أول فتح للشيت — لو فيه حزمة مستوردة، الشيت بيفتح عليها،
  /// لأنها اللي المستخدم لسه ضايفها.
  Future<void> _appendLocalPacks({required bool openOnLocal}) async {
    List<StickerPack> local;
    try {
      local = await LocalStickerPacks.instance.packs();
    } catch (_) {
      return;
    }
    if (!mounted || local.isEmpty) return;
    final current = _packs;
    if (current == null) return;
    // الحزمة المحلية ممكن تكون اتضافت من إشعار تاني في النص.
    final existing = current.map((pack) => pack.id).toSet();
    final fresh = local.where((pack) => !existing.contains(pack.id)).toList();
    if (fresh.isEmpty) return;
    setState(() {
      _packs = <StickerPack>[...current, ...fresh];
      if (openOnLocal) {
        final index =
            _packs!.indexWhere((pack) => LocalStickerPacks.isLocalId(pack.id));
        if (index >= 0) _tab = index;
      }
    });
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
    final wasEmpty = _packs == null;
    setState(() {
      _packs = packs;
      _error = null;
      if (_tab >= packs.length) _tab = 0;
    });
    // تأجيل قراءة الحزم المحلية لما بعد أول frame حتى لا يعطّل فتح الشيت.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(_appendLocalPacks(openOnLocal: wasEmpty));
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

    // المفضلة المحلية (المدمجة/المحلية) **الأول وفي try لوحده**: مش محتاجة
    // شبكة ولا تسجيل دخول. لما كانت جوه نفس try بتاع السيرفر، أي فشل من
    // السيرفر (مش مسجّل/أوفلاين) كان بياخد معاه المفضلة المحلية كمان —
    // يعني نفس العيب اللي الإصلاح ده بيمنعه كان بيفضل موجود في أوفلاين.
    List<String> local = const <String>[];
    try {
      local = await LocalStickerFavorites.instance.load();
      if (!mounted) return;
      setState(() => _favoriteIds = <String>[...local]);
    } catch (_) {
      // مفيش تخزين متاح: بنكمّل باللى جاي من السيرفر.
    }

    try {
      final favorites = await widget.store.favoriteStickerIds();
      if (!mounted) return;
      setState(() {
        _favoriteIds = <String>[
          ...local,
          for (final id in favorites)
            if (!local.contains(id)) id,
        ];
      });
    } catch (_) {
      // المستخدم مش مسجّل دخول أو النت قطع: مفضلة السيرفر مش هتظهر،
      // والمحلية فوق اتحمّلت خلاص فالشيت شغال.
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

  /// استيراد حزم من مجلد واتساب (SAF).
  ///
  /// مسار مختلف عن [StickerFileAccess]: مفيش إذن تخزين وقت تشغيل هنا —
  /// المستخدم بيختار المجلد بنفسه مرة واحدة، والصلاحية بتفضل محفوظة.
  Future<void> _importFolder() async {
    if (_importing) return;
    setState(() => _importing = true);
    try {
      final added = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => const StickerFolderImportScreen(),
        ),
      );
      if (!mounted) return;
      if (added == true) await _load();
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

  /// «إنشاء ملصق» من صورة: نفس محرّر القص اللي بيطلع من عارض الصور، والحفظ
  /// بيروح لـ«ملصقاتي».
  ///
  /// المسار ده كان مدفون في ورقة المرفقات («ملصق جديد») وفي عارض الصور، ومش
  /// موجود في مكانه الطبيعي جوه لوحة الملصقات. بعد ما المحرّر يرجع بنتيجة
  /// بنعيد قراءة الحزم عشان الملصق الجديد يبان في الشبكة على طول.
  ///
  /// [widget.sink] و[widget.ownerId] بيتنقلوا للمحرّر زي ما هم: في الإنتاج
  /// الاتنين `null` فالمحرّر بيعمل sink السيرفر بنفسه، وفي الاختبار
  /// بيدخلوا مخزن وهمي فالملصق بيتحفظ جوّا الاختبار بس.
  Future<void> _createSticker() async {
    if (_creating) return;
    setState(() {
      _creating = true;
      _error = null;
    });
    try {
      PickedMedia? picked;
      try {
        picked = await MediaService.instance.pickImage();
      } catch (_) {
        if (mounted) setState(() => _error = 'مش قادر أفتح المعرض');
        return;
      }
      if (!mounted || picked == null) return;
      final File? file = picked.localFile;
      // على الويب مفيش ملف على الجهاز: الصورة بتوصل بايتات بس، والمحرّر
      // بياخد البايتات بدل الملف.
      final Uint8List? bytes = picked.bytes;
      if (file == null && bytes == null) {
        if (mounted) setState(() => _error = 'مش قادر أجهّز الصورة');
        return;
      }
      final CreatedSticker? created = await Navigator.of(context)
          .push<CreatedSticker>(AppPageRoute<CreatedSticker>(
        builder: (_) => StickerEditorScreen(
          image: file,
          bytes: bytes,
          sink: widget.sink,
          ownerId: widget.ownerId,
          store: widget.store,
          imageConverter: widget.imageConverter,
        ),
      ));
      if (!mounted || created == null) return;
      await _load();
      if (!mounted) return;
      final int savedIndex =
          _packs?.indexWhere((pack) => pack.id == created.packId) ?? -1;
      if (savedIndex >= 0) setState(() => _tab = savedIndex);
    } finally {
      if (mounted) setState(() => _creating = false);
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
    // الحزمة المستوردة مالهاش صف على السيرفر: الحذف من الجهاز نفسه
    // (الملفات + قاعدة البيانات المحلية).
    if (LocalStickerPacks.isLocalId(pack.id)) {
      bool deleted = false;
      try {
        deleted = await StickerRepository.instance
            .deletePack(LocalStickerPacks.packKeyOf(pack.id));
      } catch (_) {
        deleted = false;
      }
      if (!mounted) return;
      if (!deleted) {
        setState(() {
          _removing = null;
          _error = 'مش قادرين نحذف الحزمة دلوقتي — جرّب تاني.';
        });
        return;
      }
      _dropPackFromList(pack);
      return;
    }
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
    _dropPackFromList(pack);
  }

  /// شيل الحزمة من القايمة بعد ما الحذف نجح (سيرفر أو جهاز).
  void _dropPackFromList(StickerPack pack) {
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

  /// اختيار ملصق: الشيت بيقفل ويرجع العنصر للشات. التسجيل في «الأخيرة»
  /// مسؤولية مسار الإرسال بعد نجاحه، عشان الملصق الفاشل ما يظهرش كأنه اتبعت.
  void _pick(StickerItem sticker) {
    Navigator.of(context).pop(sticker);
  }

  /// نجمة المفضلة: تحديث فوري في الواجهة، ولو النداء فشل بنرجّع الحالة.
  ///
  /// الملصق المدمج/المحلي مالوش صف في `stickers`، فالسيرفر مايقدرش يحفظه؛
  /// دول بيتحفظوا على الجهاز ([LocalStickerFavorites])، والباقي زي ما هو.
  Future<void> _toggleFavorite(StickerItem sticker) async {
    final wasFavorite = _favoriteIds.contains(sticker.id);
    final bool localOnly =
        BuiltinStickers.isBuiltinPath(sticker.path) || sticker.isLocalFile;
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
      if (localOnly) {
        await LocalStickerFavorites.instance
            .set(sticker.id, favorite: !wasFavorite);
      } else {
        await widget.store.toggleFavorite(sticker.id, isFavorite: wasFavorite);
      }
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
    final first = packs.indexWhere(
      (p) =>
          p.id != BuiltinStickers.packId && !LocalStickerPacks.isLocalId(p.id),
    );
    return first < 0 ? packs.length : first;
  }

  // ignore: unused_element
  int _serverPackCount(List<StickerPack> packs) {
    return packs
        .where((p) =>
            p.id != BuiltinStickers.packId &&
            !LocalStickerPacks.isLocalId(p.id))
        .length;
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
    if (LocalStickerPacks.isLocalId(packs[index].id) ||
        LocalStickerPacks.isLocalId(packs[target].id)) {
      return;
    }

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
          if (pack.id != BuiltinStickers.packId &&
              !LocalStickerPacks.isLocalId(pack.id))
            pack.id,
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
    final packNameOf = <String, String>{
      for (final pack in packs)
        for (final sticker in pack.stickers)
          sticker.id: pack.name.toLowerCase(),
    };
    final byId = <String, StickerItem>{
      for (final pack in packs)
        for (final sticker in pack.stickers) sticker.id: sticker,
    };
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
                sticker.path.toLowerCase().contains(query) ||
                sticker.emojis.toLowerCase().contains(query) ||
                (packNameOf[sticker.id] ?? '').contains(query) ||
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
        // النص القديم كان بيدل على «النجمة اللي فوق أي ملصق» — والنجمة
        // مش موجودة على الملصقات المدمجة، فمستخدم جديد كان بيدور على حاجة
        // مش موجودة. الإضافة بقت من شيت الضغط المطوّل لكل الملصقات.
        description: 'اضغط مطوّل على أي ملصق واختار «المفضلة» عشان تلاقيه '
            'هنا بسرعة.',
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

  /// هيدر واحد مشترك لحالات الملصقات وGIF والإيموجي، بأبعاد لقطة واتساب.
  Widget _header() {
    return SizedBox(
      height: _searchOpen
          ? StickerPanelMetrics.searchRowHeight
          : StickerPanelMetrics.headerRowHeight,
      child: _searchOpen ? _searchRow() : _pillRow(),
    );
  }

  /// صف البحث: بيفتح من أيقونة البحث ويقفل بزر الإغلاق.
  Widget _searchRow() {
    return Row(
      children: <Widget>[
        Expanded(
          child: TextField(
            key: const ValueKey<String>('sticker_search_field'),
            controller: _searchController,
            autofocus: true,
            onChanged: (value) => setState(() => _query = value),
            style: context.typography.body.copyWith(
              fontSize: TypeSizes.s14,
              color: context.colors.textPrimary,
            ),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'بحث في الملصقات',
              prefixIcon: Icon(Icons.search, size: Sizes.iconSm),
            ),
          ),
        ),
        IconButton(
          key: const ValueKey<String>('sticker_search_close'),
          tooltip: 'قفل البحث',
          visualDensity: VisualDensity.compact,
          onPressed: () {
            _searchController.clear();
            setState(() {
              _query = '';
              _searchOpen = false;
            });
          },
          icon: const Icon(Icons.close, size: Sizes.iconSm),
        ),
      ],
    );
  }

  /// هيدر لوحة الملصقات: إدارة على الشمال، كبسولة في النص، وبحث على اليمين.
  Widget _pillRow() {
    return Row(
      children: <Widget>[
        IconButton(
          key: const ValueKey<String>('sticker_search_open'),
          tooltip: 'بحث',
          visualDensity: VisualDensity.compact,
          onPressed: () => setState(() => _searchOpen = true),
          icon: const Icon(Icons.search,
              size: Sizes.iconLg, color: StickerPanelMetrics.modeSelected),
        ),
        Expanded(child: Center(child: _modePill())),
        TextButton(
          key: const ValueKey<String>('sticker_panel_manage'),
          onPressed: _openManage,
          style: TextButton.styleFrom(
            foregroundColor: StickerPanelMetrics.headerMuted,
            padding: const EdgeInsets.symmetric(horizontal: Space.u8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: const Text('إدارة'),
        ),
      ],
    );
  }

  /// كبسولة واحدة مقسومة تلات أقسام: إيموجي (اليمين، أول عنصر في RTL)،
  /// GIF، والملصقات (الشمال) — زي شريط التابات السفلي في واتساب
  /// (ب-١٥ / ن-٥: إيموجي / GIF / ملصقات).
  ///
  /// إيموجي بيفضل يفتح المنتقي المنفصل (بترجّع إيموجي بيتحط في الحقل)،
  /// وGIF والملصقات بيبدّلوا جسم اللوحة.
  Widget _modePill() {
    final Color border = context.colors.border;
    return Container(
      key: const ValueKey<String>('sticker_mode_pill'),
      width: StickerPanelMetrics.modePillWidth,
      height: StickerPanelMetrics.modePillHeight,
      decoration: BoxDecoration(
        borderRadius:
            BorderRadius.circular(StickerPanelMetrics.modePillHeight / 2),
        border: Border.all(color: border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        children: <Widget>[
          Expanded(
            child: _modeSegment(
              key: const ValueKey<String>('sticker_tab_emoji'),
              icon: Icons.emoji_emotions_outlined,
              selected: _emojiMode,
              onTap: () => setState(() => _mode = 1),
            ),
          ),
          Container(width: Sizes.borderWidth, color: border),
          Expanded(
            child: _modeSegment(
              key: const ValueKey<String>('sticker_tab_gif'),
              icon: Icons.gif_box_outlined,
              selected: _gifMode,
              onTap: () => setState(() => _mode = 2),
            ),
          ),
          Container(width: Sizes.borderWidth, color: border),
          Expanded(
            child: _modeSegment(
              key: const ValueKey<String>('sticker_mode_stickers'),
              icon: Icons.sticky_note_2_outlined,
              selected: !_emojiMode && !_gifMode,
              onTap: () => setState(() => _mode = 0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeSegment({
    required Key key,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        color: selected ? StickerPanelMetrics.selectedModeBackground : null,
        alignment: Alignment.center,
        child: Icon(
          icon,
          size: Sizes.iconMd,
          color: selected
              ? StickerPanelMetrics.modeSelected
              : StickerPanelMetrics.modeMuted,
        ),
      ),
    );
  }

  /// شيب واحد في الشريط العلوي.
  // ignore: unused_element
  Widget _chip(String label,
      {required bool selected, required VoidCallback onTap}) {
    return ChoiceChip(
      label: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.sizeOf(context).width * 0.5,
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.texts.labelSmall!.copyWith(
            color: selected
                ? context.colors.onPrimary
                : context.colors.textSecondary,
          ),
        ),
      ),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }

  /// شريط الحزم: أيقونة الإدارة/الإضافة على الشمال، الحزم في النص، والمفضلة على اليمين.
  Widget _tabsBar(List<StickerPack> packs) {
    return Container(
      key: const ValueKey<String>('sticker_tabs_bar'),
      height: StickerPanelMetrics.tabsBarHeight,
      decoration: BoxDecoration(
        color: StickerPanelMetrics.panelBackground,
        border: Border(top: BorderSide(color: context.colors.border, width: 1)),
      ),
      child: Row(
        children: <Widget>[
          _railAction(
            key: const ValueKey<String>('sticker_tab_favorites'),
            icon: Icons.star_border,
            iconSize: 18,
            tooltip: 'المفضلة',
            onTap: () => setState(() => _tab = _favoritesTab),
            selected: _tab == _favoritesTab,
          ),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.zero,
              child: Row(
                children: <Widget>[
                  for (var i = 0; i < packs.length; i++) _packIcon(packs[i], i),
                ],
              ),
            ),
          ),
          _railAction(
            key: const ValueKey<String>('sticker_tab_add'),
            icon: Icons.add_box_outlined,
            iconSize: 28,
            tooltip: 'إدارة الحزم وإضافة ملصقات',
            onTap: _openManage,
            selected: false,
          ),
        ],
      ),
    );
  }

  Widget _railAction({
    required Key key,
    required IconData icon,
    double iconSize = Sizes.iconMd,
    required String tooltip,
    required VoidCallback onTap,
    required bool selected,
  }) {
    return SizedBox(
      width: StickerPanelMetrics.railActionSlot,
      height: StickerPanelMetrics.tabsBarHeight,
      child: IconButton(
        key: key,
        tooltip: tooltip,
        onPressed: onTap,
        icon: Icon(
          icon,
          size: iconSize,
          color:
              selected ? context.colors.primary : context.colors.textSecondary,
        ),
      ),
    );
  }

  /// كل عنصر هنا راجع من installedPacks، לכן ה-badge מציג שהוא כבר مضاف.
  /// مفيش metadata في StickerPack تميّز الحزم المتحركة.
  Widget _packIcon(StickerPack pack, int index) {
    final bool selected = _tab == index;
    final String? imagePath = pack.trayPath ??
        (pack.stickers.isNotEmpty ? pack.stickers.first.path : null);
    final Widget image = imagePath == null
        ? Icon(Icons.emoji_emotions_outlined,
            size: Sizes.iconMd, color: context.colors.textSecondary)
        : imagePath.startsWith('assets/')
            ? Image(
                // أيقونة الحزمة ٢٨dp: بلا فك بالمقاس كانت بتفك صورة
                // الحزمة كاملة لكل تاب ظاهر.
                image: assetDecoded(
                  imagePath,
                  logicalWidth: StickerPanelMetrics.packIconSize,
                  devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                ),
                fit: BoxFit.cover,
              )
            : CachedMediaImage(
                path: imagePath,
                bucket: StickerImportService.bucket,
                fit: BoxFit.cover,
                alwaysLoad: true,
                errorWidget: Icon(Icons.emoji_emotions_outlined,
                    size: Sizes.iconMd, color: context.colors.textSecondary),
              );
    final VoidCallback? onLongPress = _removing != null
        ? null
        : pack.id == BuiltinStickers.packId
            ? () => showAppDialog<void>(
                  context: context,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('الحزمة مدمجة'),
                    content:
                        const Text('الحزمة دي موجودة جوه التطبيق ومش بتتحذف.'),
                    actions: <Widget>[
                      TextButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        child: const Text('تمام'),
                      ),
                    ],
                  ),
                )
            : () => unawaited(_removePack(pack));

    return Tooltip(
      message: pack.name,
      child: InkWell(
        key: ValueKey<String>('pack_touch_target_${pack.id}'),
        onTap: () => setState(() {
          _tab = index;
          _query = '';
          _searchController.clear();
        }),
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(StickerPanelMetrics.packIconSize),
        child: SizedBox(
          width: StickerPanelMetrics.packIconSize +
              StickerPanelMetrics.packIconGap,
          height: StickerPanelMetrics.packTouchHeight,
          child: Center(
            child: SizedBox(
              width: StickerPanelMetrics.packIconSize,
              height: StickerPanelMetrics.packIconSize,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Container(
                    key: ValueKey<String>('pack_tab_${pack.id}'),
                    width: StickerPanelMetrics.packIconSize,
                    height: StickerPanelMetrics.packIconSize,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: context.colors.selectedRowBg,
                      border: selected
                          ? Border.all(color: context.colors.primary, width: 2)
                          : null,
                    ),
                    child: image,
                  ),
                  Positioned(
                    bottom: -1,
                    left: -1,
                    width: StickerPanelMetrics.packAddBadgeSize,
                    height: StickerPanelMetrics.packAddBadgeSize,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: StickerPanelMetrics.panelBackground,
                        border:
                            Border.all(color: context.colors.border, width: 1),
                      ),
                      child: Icon(Icons.add,
                          size: Sizes.iconMicro, color: context.colors.textPrimary),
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

  bool _canReorderPack(StickerPack pack) {
    if (pack.id == BuiltinStickers.packId ||
        LocalStickerPacks.isLocalId(pack.id) ||
        !_caps.reorderStickers) {
      return false;
    }
    final String? me = widget.store.currentUserId;
    return pack.ownerId == null || pack.ownerId == me;
  }

  /// تاب «إدارة» (فريم `g_296`): كل الحزم بعدد ملصقاتها، حذف الحزم
  /// اللي من عندنا، وزرارَي الاستيراد. كل صف بيعمل حاجة فعلية.
  Future<void> _openManage() async {
    final packs = _packs ?? const <StickerPack>[];
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      scrollBody: false,
      builder: (sheetContext) => RsBottomSheetFrame(
        padding: EdgeInsets.zero,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u16, Space.u16, Space.u8),
              // **العنوان مرن مش ثابت.** الهيدر ده فيه ٥ أزرار (الأخيرة،
              // إنشاء، استيراد، حزمة واتساب، مجلد واتساب) والعنوان. على
              // تليفون ٣٩٠ العرض المتاح ٣٨٠، والصف كان بيطفح ٢٢ بكسل
              // (RenderFlex overflowed by 22 pixels) — يعني آخر زرار
              // مقصوص ومش بيتدوس. العنوان بياخد اللي فاضل وبيتقصّ بنقاط.
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: Text(
                      'إدارة الملصقات',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: sheetContext.typography.listTitle.copyWith(
                        fontSize: TypeSizes.s16,
                        color: sheetContext.colors.textPrimary,
                      ),
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const ValueKey<String>('sticker_tab_recents'),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      setState(() => _tab = _recentsTab);
                    },
                    child: const Text('الأخيرة'),
                  ),
                  if (_createInEmptyHeader)
                    IconButton(
                      key:
                          const ValueKey<String>('sticker_create_empty_action'),
                      tooltip: 'إنشاء ملصق من صورة',
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        unawaited(_createSticker());
                      },
                      icon: const Icon(Icons.add, size: Sizes.iconSm),
                    ),
                  TextButton.icon(
                    key: const ValueKey<String>('sticker_import_button'),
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
                  IconButton(
                    key: const ValueKey<String>('sticker_folder_import_button'),
                    tooltip: 'استيراد من مجلد واتساب',
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      unawaited(_importFolder());
                    },
                    icon: const Icon(Icons.folder_special_outlined,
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
                  final canReorder = _canReorderPack(pack);
                  return ListTile(
                    key: ValueKey<String>('manage_pack_${pack.id}'),
                    leading: Icon(
                      Icons.emoji_emotions_outlined,
                      size: Sizes.iconMd,
                      color: sheetContext.colors.textSecondary,
                    ),
                    title: Text(pack.name),
                    subtitle: Text('${pack.stickers.length} ملصق'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (canReorder)
                          IconButton(
                            key: const ValueKey<String>(
                                'sticker_pack_reorder_button'),
                            tooltip: 'ترتيب ملصقات الحزمة',
                            icon:
                                const Icon(Icons.swap_vert, size: Sizes.iconSm),
                            onPressed: () async {
                              Navigator.of(sheetContext).pop();
                              await _reorderStickers(pack);
                            },
                          ),
                        if (canDelete)
                          IconButton(
                            tooltip: 'حذف الحزمة',
                            icon: const Icon(Icons.delete_outline,
                                size: Sizes.iconMd),
                            color: sheetContext.colors.danger,
                            onPressed: () async {
                              Navigator.of(sheetContext).pop();
                              await _removePack(pack);
                            },
                          ),
                      ],
                    ),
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

  StickerPack? _packFor(StickerItem sticker) {
    for (final pack in _packs ?? const <StickerPack>[]) {
      for (final item in pack.stickers) {
        if (item.id == sticker.id) return pack;
      }
    }
    return null;
  }

  Future<void> _openStickerActions(StickerItem sticker) async {
    final knownPack = _packFor(sticker);
    final pack = knownPack ??
        StickerPack(
          id: 'recent:${sticker.id}',
          name: 'الأخيرة',
          stickers: <StickerItem>[sticker],
        );
    final packs = _packs ?? const <StickerPack>[];
    final index =
        knownPack == null ? -1 : packs.indexWhere((p) => p.id == knownPack.id);
    final first = _firstServerIndex(packs);
    final bool onServer = knownPack != null &&
        pack.id != BuiltinStickers.packId &&
        !LocalStickerPacks.isLocalId(pack.id) &&
        !BuiltinStickers.isBuiltinPath(sticker.path);
    await showStickerActions(
      context,
      pack: pack,
      sticker: sticker,
      isFavorite: _favoriteIds.contains(sticker.id),
      // المدمجة والمحلية بتتقضل على الجهاز ([LocalStickerFavorites])، والباقي
      // على السيرفر — فكل ملصق يقدر يتقضل، مش السيرفر بس.
      canFavorite: onServer ||
          BuiltinStickers.isBuiltinPath(sticker.path) ||
          sticker.isLocalFile,
      canReorder: onServer && index > first,
      canDelete: onServer,
      canOpenPack: knownPack != null,
      canAddToPack: onServer && _caps.known && _caps.addToPack,
      canEdit: onServer && _caps.known && _caps.editSticker,
      sharedAcrossPacks: _sharedAcrossPacks(pack, sticker),
      onToggleFavorite: () => _toggleFavorite(sticker),
      onOpenPack: () {
        if (knownPack == null || !mounted) return;
        unawaited(_openPackAndSend(pack));
      },
      onMoveToTop: () =>
          knownPack == null ? Future<void>.value() : _movePackToTop(pack),
      onDelete: () => knownPack == null
          ? Future<void>.value()
          : _deleteSticker(pack, sticker),
      onAddToPack: () =>
          knownPack == null ? Future<void>.value() : _addToPack(pack, sticker),
      onEdit: () => knownPack == null
          ? Future<void>.value()
          : _editSticker(pack, sticker),
    );
  }

  /// فتح «عرض حزمة الملصقات» واختيار ملصق منها.
  ///
  /// الشاشة بترجّع الملصق اللي اتضغط، وهنا بنقفل الشيت بنفس مسار
  /// [_pick] — فالإرسال واختيار الملصق من الشبكة بيمشوا في طريق واحد.
  Future<void> _openPackAndSend(StickerPack pack) async {
    final picked = await Navigator.of(context).push<StickerItem>(
      StickerPackPreviewScreen.route(pack),
    );
    if (!mounted || picked == null) return;
    _pick(picked);
  }

  bool _sharedAcrossPacks(StickerPack pack, StickerItem sticker) {
    for (final StickerPack other in _packs ?? const <StickerPack>[]) {
      if (other.id == pack.id) continue;
      for (final StickerItem item in other.stickers) {
        if (item.path == sticker.path) return true;
      }
    }
    return false;
  }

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
              stickers: <StickerItem>[
                for (var i = 0; i < ordered.length; i++)
                  StickerItem(
                    id: ordered[i].id,
                    path: ordered[i].path,
                    emojis: ordered[i].emojis,
                    position: i,
                  ),
              ],
            ),
      ];
    });
  }

  List<StickerPack> _addTargets(StickerPack source) {
    final String? me = widget.store.currentUserId;
    return <StickerPack>[
      for (final StickerPack pack in _packs ?? const <StickerPack>[])
        if (pack.id != source.id &&
            pack.id != BuiltinStickers.packId &&
            !LocalStickerPacks.isLocalId(pack.id))
          if (me == null || pack.ownerId == null || pack.ownerId == me) pack,
    ];
  }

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
      setState(() =>
          _error = 'مش قادر أضيف الملصق للحزمة دي — الحزمة لازم تكون بتاعتك.');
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
                  position: nextStickerPosition(item.stickers),
                ),
              ],
            ),
      ];
    });
    // تأكيد: الإضافة كانت بتنجح في صمت — الحزمة الهدف بتتغير في مكان
    // تاني في الشيت، فالمستخدم مش شايف إن حاجة حصلت أصلًا.
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(content: Text('اتضاف لحزمة «${target.name}»')),
    );
  }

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

  Future<void> _movePackToTop(StickerPack pack) async {
    final packs = _packs;
    if (packs == null || _reordering || _removing != null) return;
    final from = packs.indexWhere((p) => p.id == pack.id);
    final first = _firstServerIndex(packs);
    if (from < 0 || from == first || LocalStickerPacks.isLocalId(pack.id)) {
      return;
    }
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
          if (item.id != BuiltinStickers.packId &&
              !LocalStickerPacks.isLocalId(item.id))
            item.id,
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
          color: isFavorite
              ? context.colors.accentGold
              : context.colors.textSecondary,
          semanticLabel: isFavorite ? 'شيل من المفضلة' : 'ضيف للمفضلة',
        ),
      ),
    );
  }

  Widget _stickerTile(StickerItem sticker, {int? index, int? total}) {
    // النجمة فوق البلاطة للسيرفرية بس (اللى ليها صف في `stickers`).
    // المدمجة والمحلية بتتقضل من شيت الضغط المطوّل وبتتحفظ على الجهاز،
    // فما ينفعش نحط نجمة على كل بلاطة مدمجة ونزوّد عنصر فوق كل واحدة من
    // ١٦٠ ملصق وياخد ضغطة الزاوية من الإرسال.
    final showStar =
        !BuiltinStickers.isBuiltinPath(sticker.path) && !sticker.isLocalFile;
    // فك الترميز بحجم البلاطة الفعلي مش بحجم الملف: ملصق ١٠٢٤×١٠٢٤ كان
    // بيتفك كامل (٤ ميجا في الذاكرة) عشان يترسم في مربع ٦٤.
    // `CachedMediaImage` بيحسب ده جوّاه (وعلى الويب ممنوع تمريره)، فبنلمس
    // فرعي `Image.file` و`Image.asset` بس.
    //
    // `policy: fit` مش الافتراضي `exact`: تمرير عرض وطول مع بعض في `exact`
    // بيفك **أي** ملصق مش مربع (٥١٢×٢٥٦) كمربع، فيتفعص قبل `BoxFit.contain`.
    // و`math.max(1, …)` عشان كثافة شاشة صغيرة ما تطلعش صفر (صفر = مفيش فك).
    final double imageSide = StickerPanelMetrics.gridCellSide(
      math.min(MediaQuery.sizeOf(context).width, Layout.maxWidthSheet),
    );
    // حساب واحد لكل صور العرض المحلي في الريبو (`decodedProvider`):
    // كان الحساب ده مكرّر هنا وفي الفقاعة وأيقونة التاب، وكل واحد بيحسبه
    // بطريقته. `CachedMediaImage` بيفك بنفسه (وعلى الويب ممنوع تمريره).
    ImageProvider tileImage(ImageProvider raw) => decodedProvider(
          raw,
          logicalWidth: imageSide,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
    final String label = index != null && total != null
        ? 'ملصق ${Ar.number(index + 1)} من ${Ar.number(total)}'
        : 'ملصق';
    return Stack(
      children: <Widget>[
        Positioned.fill(
          child: InkWell(
            key: ValueKey<String>('sticker_tile_${sticker.id}'),
            onTap: () => _pick(sticker),
            onLongPress: () => _openStickerActions(sticker),
            borderRadius: BorderRadius.circular(Radii.r12),
            overlayColor: WidgetStatePropertyAll<Color>(
              context.colors.pressedOverlay,
            ),
            child: RepaintBoundary(
              child: sticker.isLocalFile
                  ? Image(
                      image: tileImage(FileImage(File(sticker.path))),
                      semanticLabel: 'ملصق',
                      width: imageSide,
                      height: imageSide,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => Icon(
                        Icons.emoji_emotions_outlined,
                        color: context.colors.textSecondary,
                      ),
                    )
                  : sticker.path.startsWith('assets/')
                      ? Image(
                          image: tileImage(AssetImage(sticker.path)),
                          semanticLabel: label,
                          width: imageSide,
                          height: imageSide,
                          fit: BoxFit.contain,
                        )
                      : CachedMediaImage(
                          path: sticker.path,
                          semanticLabel: label,
                          bucket: StickerImportService.bucket,
                          width: imageSide,
                          height: imageSide,
                          fit: BoxFit.contain,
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
      child: Align(
        alignment: Alignment.bottomCenter,
        heightFactor: 1,
        child: Container(
          decoration: BoxDecoration(
            color: StickerPanelMetrics.panelBackground,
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
                  if (_emojiMode)
                    Expanded(
                      child: EmojiPanel(
                        searchQuery: _query,
                        // الإيموجي بيرجع للمحادثة زي الملصق: الشيت بيتقفل
                        // والقيمة اللي بترجع هي الإيموجي.
                        onPick: (String emoji) =>
                            Navigator.of(context).pop(emoji),
                      ),
                    )
                  else
                    Expanded(
                      child: _gifMode
                          ? const GifPanel()
                          : packs == null
                              ? const _StickerSkeletonGrid()
                              : packs.isEmpty
                                  ? _emptyPackListBody()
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

  /// بلاطة «إنشاء»: أول مربّع في الشبكة قبل الملصقات.
  ///
  /// المرجع (هـ-١ و ب-١٥): مربّع بزوايا دايرة وعلامة `+` جواه، وخلفيته أفتح
  /// شوية من اللوحة. الضغط عليه بيفتح منتقي صور والمحرّر بيعمل منه ملصق.
  Widget _createTile() {
    return InkWell(
      key: const ValueKey<String>('sticker_create_tile'),
      onTap: _creating ? null : _createSticker,
      borderRadius: BorderRadius.circular(Radii.r12),
      overlayColor: WidgetStatePropertyAll<Color>(
        context.colors.pressedOverlay,
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          // أفتح من خلفية اللوحة (`card`) زي المرجع. `hoverOverlay` طبقة
          // محايدة (نص أساسي بشفافية) فوق اللوحة، فالمربع بيبان أفتح منها
          // من غير ما ياخد لون الأكسنت — الأخضر محجوز للحالة المختارة.
          color: context.colors.hoverOverlay,
          borderRadius: BorderRadius.circular(Radii.r12),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: Sizes.iconMd,
                height: Sizes.iconMd,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: StickerTokens.addGreen,
                ),
                child: const Icon(
                    Icons.add,
                    size: Sizes.iconCompact,
                    color: IconInk.onColor,
                  ),
              ),
              const SizedBox(height: Space.u2),
              Text(
                'إنشاء\nملصق',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: FontSizes.s10,
                  height: 1.0,
                  fontWeight: FontWeight.w600,
                  color: context.colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// «إنشاء» بيتاح في تاب حزمة حقيقي، على الموبايل، وبس.
  ///
  /// - الويب: المحرّر بيفتح ملف محلي، فالزرار هناك كان بيبقى بلا فعل.
  /// - البحث: النتايج تفضل ملصقات بس؛ البلاطة مش نتيجة بحث.
  /// - المفضلة/الأخيرة: عروض مفلترة مش مكان إضافة.
  ///
  /// ومش مشروط بوجود ملصقات: حزمة فاضية لازم تلاقي طريق تعمل منه أول ملصق.
  bool get _showCreate =>
      !_web && _query.trim().isEmpty && _currentPack() != null;

  /// «إنشاء» من غير شبكة: الحالة اللي مفيش فيها ولا حزمة خالص.
  ///
  /// البلاطة مكانها في الشبكة، فلما الشبكة نفسها ما تبقاش موجودة (شاشة
  /// «مفيش ملصقات») الزرار بيلاقي مكانه في الهيدر، جنب زرار الاستيراد.
  ///
  /// ليه مش زرار تاني تحت الحالة الفاضية؟ لأن ده اتقاس: زرار تحت التاني
  /// بيدفع زرار «استيراد ملصقات» تحت حد الشاشة (اللوحة ٣٣٦ من ٩١٥)، وصف
  /// فيه الزرارين جنب بعض بياكل من مساحة وصف الحالة الفاضية فيقصه. الهيدر
  /// مش بياكل حاجة، وزرار الاستيراد بيفضل زي ما هو بالظبط.
  bool get _createInEmptyHeader => !_web && (_packs?.isEmpty ?? false);

  Widget _emptyPackListBody() {
    return AppEmptyState(
      icon: Icons.emoji_emotions_outlined,
      title: 'مفيش ملصقات لسه',
      description: 'من أي تطبيق ملصقات: اضغط «إضافة» هناك واختار '
          '«Kokly» من القائمة. أو اضغط «استيراد» وهات '
          'صور من جهازك. الملصقات اللي بتبعتها بتفضل معاك على كل أجهزتك.',
      actionLabel: 'استيراد ملصقات',
      onAction: _importing ? null : _import,
    );
  }

  Widget _buildPacksBody(List<StickerPack> packs) {
    final items = _itemsForTab(packs);
    // بلاطة «إنشاء» أول الشبكة (شوف [_showCreate]).
    final bool showCreate = _showCreate;
    final int createCount = showCreate ? 1 : 0;
    return Column(
      children: <Widget>[
        Expanded(
          child: ClipRect(
            child: items.isEmpty && !showCreate
                ? _emptyState()
                : GridView.builder(
                    key: const ValueKey<String>('sticker_grid'),
                    padding:
                        const EdgeInsets.all(StickerPanelMetrics.gridPadding),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: StickerPanelMetrics.gridColumns,
                      mainAxisSpacing: StickerPanelMetrics.gridGap,
                      crossAxisSpacing: StickerPanelMetrics.gridGap,
                    ),
                    itemCount: items.length + createCount,
                    itemBuilder: (context, index) {
                      if (showCreate && index == 0) {
                        return Center(
                          child: SizedBox.square(
                            dimension: StickerPanelMetrics.createTileSize,
                            child: _createTile(),
                          ),
                        );
                      }
                      final int itemIndex = index - createCount;
                      return _stickerTile(
                        items[itemIndex],
                        index: itemIndex,
                        total: items.length,
                      );
                    },
                  ),
          ),
        ),
        _tabsBar(packs),
      ],
    );
  }
}
