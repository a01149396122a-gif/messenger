import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/errors/app_failure.dart';
import '../../data/chat_repository.dart';
import '../../data/external_link.dart';
import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../data/send_rate_limit.dart';
import '../../domain/models/message.dart';
import '../../design/app_motion.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import '../../design/widgets/app_empty_state.dart';
import '../../design/widgets/app_header.dart';
import '../../design/widgets/app_menu.dart';
import 'media_io_stub.dart'
    if (dart.library.js_interop) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import 'cached_media_image.dart';
import 'media_viewer.dart';
import 'video_viewer_launch.dart';

/// أسماء الشهور العربية لعناوين مجموعات المعرض.
const List<String> _galleryMonths = <String>[
  'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو',
  'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
];

/// عنوان مجموعة في المعرض، زي الفيديو المرجعي: «الحديثة» لآخر أسبوع،
/// «الشهر الماضي» للشهر اللي فات، وبعد كده اسم الشهر — وبالسنة كمان لو
/// مش نفس السنة الحالية.
///
/// قبل كده كان عنوان اليوم («اليوم»/«أمس»/اسم اليوم) فوق كل مجموعة.
String gallerySectionLabel(DateTime at, {DateTime? now}) {
  final DateTime local = at.toLocal();
  final DateTime current = (now ?? DateTime.now()).toLocal();
  final DateTime day = DateTime(local.year, local.month, local.day);
  final DateTime today = DateTime(current.year, current.month, current.day);
  final int days = today.difference(day).inDays;
  if (days < 7) return 'الحديثة';
  final DateTime lastMonth = DateTime(current.year, current.month - 1, 1);
  if (local.year == lastMonth.year && local.month == lastMonth.month) {
    return 'الشهر الماضي';
  }
  final String name = _galleryMonths[local.month - 1];
  return local.year == current.year ? name : '$name ${Ar.digits(local.year.toString())}';
}

/// معرض وسائط المحادثة: صور، فيديو، ملفات، روابط، صوت.
///
/// كل تبويب بيقرأ صفحة واحدة من السيرفر ([_pageSize] عنصر) وبيزود لما
/// المستخدم ينزل — مش بيحمّل المحادثة كلها. محادثة فيها ٥٠٠٠ رسالة بتفتح
/// على أول صفحة بس، فالزمن مش بيكبر مع عدد الرسايل.
class ChatMediaGalleryScreen extends StatefulWidget {
  const ChatMediaGalleryScreen({
    super.key,
    required this.repository,
    required this.chatId,
    this.chatTitle = '',
  });

  final ChatRepository repository;
  final String chatId;
  final String chatTitle;

  static Route<void> route({
    required ChatRepository repository,
    required String chatId,
    String chatTitle = '',
  }) =>
      MaterialPageRoute<void>(
        builder: (_) => ChatMediaGalleryScreen(
          repository: repository,
          chatId: chatId,
          chatTitle: chatTitle,
        ),
      );

  @override
  State<ChatMediaGalleryScreen> createState() => _ChatMediaGalleryScreenState();
}

class _ChatMediaGalleryScreenState extends State<ChatMediaGalleryScreen>
    with SingleTickerProviderStateMixin {
  /// شرائح المعرض بنفس أسماء الفيديو المرجعي (الصور / مقاطع الفيديو /
  /// مستندات / روابط). آخر شريحة «صوت» مش «ملصقات»: الـgallery API
  /// (`loadGallery`) مفيهاش نوع ملصقات، فشريحة ملصقات كانت هتفتح على شاشة
  /// فاضية — والصوت نوع حقيقي في التطبيق وبيتعرض.
  static const List<_GalleryTabSpec> _tabs = <_GalleryTabSpec>[
    _GalleryTabSpec(GalleryKind.image, 'الصور', Icons.photo_outlined),
    _GalleryTabSpec(GalleryKind.video, 'مقاطع الفيديو', Icons.videocam_outlined),
    _GalleryTabSpec(GalleryKind.file, 'مستندات', Icons.insert_drive_file_outlined),
    _GalleryTabSpec(GalleryKind.link, 'روابط', Icons.link_rounded),
    _GalleryTabSpec(GalleryKind.sticker, 'ملصقات', Icons.emoji_emotions_outlined),
    _GalleryTabSpec(GalleryKind.voice, 'صوت', Icons.mic_none_rounded),
  ];

  late final TabController _tabsController =
      TabController(length: _tabs.length, vsync: this);

  @override
  void initState() {
    super.initState();
    // الشرائح بترسم من `_tabsController.index`، فلازم تعيد البناء لما
    // التبويب يتغيّر (سواء من الشريحة نفسها أو بالسحب على الصفحة).
    _tabsController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {});
  }

  /// وضع التحديد مملوك للشاشة الأم: الشريط العلوي هو اللي بيتحول، والتبويب
  /// بيقرأ منه ويعرض العلامات. لو التبويب كان مالك الحالة، الشريط كان لازم
  /// يسمع له — وده اللي بيكسر لما المستخدم يتنقل بين التبويبات.
  /// **الترتيب محفوظ:** `LinkedHashSet` بيرجّع العناصر بترتيب ما
  /// اتضافت، فالمشاركة تعرف مين أول واحد المستخدم اختاره.
  final Set<String> _selected = LinkedHashSet<String>();

  /// العناصر المحمّلة في كل تبويب (بترفعها التبويبات) — المشاركة محتاجة
  /// مسار الملف، والمسار مش موجود في الـid.
  final Map<GalleryKind, List<ChatMessage>> _loaded =
      <GalleryKind, List<ChatMessage>>{};

  /// ترتيب العناصر الحالي — مشترك بين كل التبويبات، زي قائمة «ترتيب بحسب»
  /// في واتساب: الاختيار بيتطبق على النافذة كلها مش على تبويب واحد.
  GallerySort _sort = GallerySort.newest;

  /// مكان زرار «ترتيب بحسب» على الشاشة — القائمة بتفتح تحته.
  final GlobalKey _sortKey = GlobalKey();

  /// فتح قائمة «ترتيب بحسب»: الأحدث / الأقدم / الأكبر حجمًا، والراديو على
  /// المختار زي واتساب.
  ///
  /// الترتيب بيتغيّر على السيرفر (شوف [ChatRepository.loadGallery])، فالتبويبات
  /// بتقرا الصفحة الأولى من جديد لما الاختيار يتغيّر.
  Future<void> _openSortMenu() async {
    final RenderBox? box =
        _sortKey.currentContext?.findRenderObject() as RenderBox?;
    final Rect anchor;
    if (box == null || !box.hasSize) {
      anchor = Rect.fromLTWH(Space.u8, MediaQuery.paddingOf(context).top + 48,
          Sizes.touchTargetMin, 1);
    } else {
      final Offset pos = box.localToGlobal(Offset.zero);
      anchor = Rect.fromLTWH(pos.dx, pos.dy + box.size.height, box.size.width, 1);
    }
    final GallerySort? picked = await showAppMenu<GallerySort>(
      context: context,
      anchor: anchor,
      color: context.p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.r8),
      ),
      semanticLabel: 'ترتيب بحسب',
      items: <PopupMenuEntry<GallerySort>>[
        // عنوان القسم: بند معطّل، مش قابل للاختيار — زي عنوان «ترتيب بحسب»
        // الصغير الرمادي في واتساب.
        const PopupMenuItem<GallerySort>(
          enabled: false,
          height: 32, // design-lint: ok (سطر عنوان في قائمة)
          padding: EdgeInsets.symmetric(horizontal: Space.u16),
          child: Text('ترتيب بحسب'),
        ),
        for (final GallerySort option in GallerySort.values)
          PopupMenuItem<GallerySort>(
            value: option,
            height: 44, // design-lint: ok (صف قائمة)
            padding: const EdgeInsets.symmetric(horizontal: Space.u16),
            child: Row(
              children: <Widget>[
                Expanded(child: Text(_sortLabel(option))),
                Icon(
                  option == _sort
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: Sizes.iconSm,
                  color: option == _sort
                      ? context.colors.accentGold
                      : context.colors.textSecondary,
                ),
              ],
            ),
          ),
      ],
    );
    if (!mounted || picked == null || picked == _sort) return;
    setState(() => _sort = picked);
  }

  static String _sortLabel(GallerySort sort) => switch (sort) {
        GallerySort.newest => 'الأحدث',
        GallerySort.oldest => 'الأقدم',
        GallerySort.largest => 'الأكبر حجمًا',
      };

  /// بيزيد لما الحذف يخلص: كل تبويب بيعيد القراءة.
  int _reloadToken = 0;

  bool get _selecting => _selected.isNotEmpty;

  void _clearSelection() => setState(_selected.clear);

  void _toggleSelected(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  /// أول عنصر **اتحدد** — بترتيب التحديد، مش بترتيب الشبكة.
  ///
  /// قبل كده كان بيلف على العناصر المحمّلة (الأحدث الأول) وبيرجّع أول واحد
  /// منها موجود في التحديد. يعني اللي يحدد الأقدم الأول وبعده الأحدث كان
  /// بيتبعت له الأحدث — عكس اللي اختاره. الاختيار نفسه محفوظ بترتيبه في
  /// [_selected]، فبندوّر بيه هو الأول.
  ChatMessage? get _firstSelected {
    for (final id in _selected) {
      for (final entry in _loaded.entries) {
        for (final message in entry.value) {
          if (message.id == id) return message;
        }
      }
    }
    return null;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  /// مشاركة المحدد — **عنصر واحد بس**.
  ///
  /// قبل كده كان بياخد أول عنصر ويسيب الباقي في السكوت، والمستخدم يحسب إن
  /// التلاتة اتبعتوا. دعم أكتر من ملف شغل أكبر (`shareMedia` بتاخد ملف
  /// واحد)، فبنقول للمستخدم بدل ما نسكت.
  Future<void> _shareSelected() async {
    // العدّاد معروف على طول، فالتنبيه بيطلع قبل أي تجهيز للملف: المستخدم
    // بيعرف إن المشاركة لعنصر واحد من غير ما يستنى تحميل.
    if (_selected.length > 1) {
      _toast('المشاركة لعنصر واحد بس — بشارك الأول');
    }
    final path = _firstSelected?.attachmentPath;
    if (path == null) {
      _toast('مش قادر أجهّز الملف — اتأكد إنه اتحمّل وجرّب تاني');
      return;
    }
    // **على الويب مفيش ملفات محلية:** المشاركة بتقرا البايتس من اللينك
    // الموقّع، فبعت `url: null` كان بيخليها ترجع فاشلة على طول — يعني
    // المشاركة من المعرض ما كانتش بتشتغل على الويب خالص. العارض بيعمل
    // نفس الحاجة (`media_viewer.dart`).
    //
    // من غير كاش عن قصد: المشاركة بتحصل مرة واحدة، والكاش اللي في التبويب
    // (`_signedUrls`) مش في نطاق الشاشة دي أصلًا.
    final String? url = kIsWeb
        ? await MediaService.instance.signedUrl(path)
        : null;
    if (!mounted) return;
    final file = kIsWeb ? null : await MediaCache.instance.get(path);
    if (!mounted) return;
    if (file == null && !kIsWeb) {
      _toast('مش قادر أجهّز الملف — اتأكد إنه اتحمّل وجرّب تاني');
      return;
    }
    final ok = await media_io.shareMedia(
      url: url,
      filePath: file?.path,
      fileName: path.split('/').last,
    );
    if (!mounted || ok) return;
    _toast('مش قادر أشارك الملف');
  }

  /// «حذف للجميع» لكل المحدد.
  ///
  /// **قبل كده كان بيحذف على طول من غير أي سؤال**، والمسار العادي في
  /// المحادثة بيسأل دايمًا. تحديد غلطة واحدة هنا كان كفاية إن صور تتشال من
  /// عند كل اللي في المحادثة، ومفيش تراجع (الحذف للجميع بيتنفّذ فورًا).
  Future<void> _deleteSelected() async {
    final ids = _selected.toList(growable: false);
    if (ids.isEmpty) return;
    final bool? confirmed = await _confirmDeleteSelected(ids.length);
    if (confirmed != true || !mounted) return;
    var deleted = 0;
    Object? firstError;
    for (final id in ids) {
      try {
        await widget.repository
            .deleteMessage(chatId: widget.chatId, messageId: id);
        deleted++;
      } catch (error) {
        // بنكمّل الباقي: عنصر أقدم من نافذة الحذف ما يمنعش اللي جواها.
        firstError ??= error;
      }
    }
    if (!mounted) return;
    // أي محاولة حصلت = نعيد القراءة، وإلا المحذوف يفضل معروض كأنه موجود.
    setState(() {
      _selected.clear();
      _reloadToken++;
    });
    if (firstError == null) {
      _toast('اتحذف');
      return;
    }
    // **بنقول الحقيقة.** «مش قادر أحذف» بعد ما جزء اتحذف فعلًا كانت رسالة
    // مضلّلة: المستخدم إما يحسب مفيش حاجة اتشالت أو يحسب كله اتشال.
    final SendRateLimit? rate = SendRateLimit.from(firstError);
    final String reason = rate != null
        ? 'حذفت بسرعة أكتر من المسموح — ${rate.message}'
        : deletionFailureMessage(firstError, what: 'الحذف للجميع');
    _toast(
      deleted == 0
          ? reason
          : 'اتحذف ${Ar.number(deleted)} من ${Ar.number(ids.length)} — $reason',
    );
  }

  /// تأكيد الحذف الجماعي، وبيعرض العدد.
  Future<bool?> _confirmDeleteSelected(int count) {
    return showAppDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) => AlertDialog(
        title: Text(
          count == 1 ? 'حذف للجميع' : 'حذف ${Ar.number(count)} عناصر للجميع',
        ),
        content: Text(
          count == 1
              ? 'هيتشال من عندك وعند كل اللي في المحادثة. مفيش تراجع.'
              : 'هيتشالوا من عندك وعند كل اللي في المحادثة. مفيش تراجع.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'حذف',
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabsController.removeListener(_onTabChanged);
    _tabsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // وضع التحديد بيحوّل نفس الشريط العلوي: قفل + عدّاد + مشاركة/حذف،
      // بدل عنوان الشاشة — زي واتساب، مش شريط تاني جوه التبويب.
      appBar: _selecting
          ? AppHeader(
              title: Ar.number(_selected.length),
              leading: IconButton(
                tooltip: 'إلغاء التحديد',
                icon: const Icon(Icons.close),
                onPressed: _clearSelection,
              ),
              actions: <AppHeaderAction>[
                AppHeaderAction(
                  icon: Icons.share_outlined,
                  tooltip: 'مشاركة',
                  onPressed: () => unawaited(_shareSelected()),
                ),
                AppHeaderAction(
                  icon: Icons.delete_outline,
                  tooltip: 'حذف',
                  onPressed: () => unawaited(_deleteSelected()),
                ),
              ],
            )
          : SettingsAppBar(
              'جميع الوسائط',
              // ل-٤: زرار «ترتيب بحسب» في الهيدر بيفتح قائمة الأحدث/الأقدم/
              // الأكبر. من غير وضع التحديد — التحديد ليه هيدره هو.
              headerActions: <AppHeaderAction>[
                AppHeaderAction(
                  key: _sortKey,
                  icon: Icons.swap_vert,
                  tooltip: 'ترتيب بحسب',
                  onPressed: () => unawaited(_openSortMenu()),
                ),
              ],
            ),
      body: Column(
        children: <Widget>[
          // شريط شرائح قابل للتمرير زي الفيديو المرجعي (كان TabBar ثابت
          // بأسماء تانية: صور/فيديو/ملفات/روابط/صوت).
          // السحب بالماوس: على الويب `ScrollBehavior` الافتراضي بيستثني
          // الماوس من الـdrag، فالشريط الأفقي كان مستحيل يتزحلق — و«صوت»
          // و«ملصقات» يفضلوا بره الشاشة على ٤١٢ ومش بيتوصلهم. الماوس
          // والتاتش باد بقوا زي الصباع.
          ScrollConfiguration(
            behavior: ScrollConfiguration.of(context).copyWith(
              dragDevices: <PointerDeviceKind>{
                PointerDeviceKind.touch,
                PointerDeviceKind.mouse,
                PointerDeviceKind.trackpad,
                PointerDeviceKind.stylus,
              },
            ),
            child: _ChipStrip(
              tabs: _tabs,
              index: _tabsController.index,
              onSelected: (int index) {
                _tabsController.animateTo(index);
                setState(() {});
              },
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabsController,
              children: <Widget>[
                for (final spec in _tabs)
                  _GalleryTab(
                    key: ValueKey<GalleryKind>(spec.kind),
                    repository: widget.repository,
                    chatId: widget.chatId,
                    kind: spec.kind,
                    sort: _sort,
                    onItems: (items) => _loaded[spec.kind] = items,
                    selecting: _selecting,
                    selectedIds: _selected,
                    onToggleSelected: _toggleSelected,
                    reloadToken: _reloadToken,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// شريط الشرائح: أقراص قابلة للتمرير أفقيًا، المختار منها بلون العلامة.
class _ChipStrip extends StatelessWidget {
  const _ChipStrip({
    required this.tabs,
    required this.index,
    required this.onSelected,
  });

  final List<_GalleryTabSpec> tabs;
  final int index;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return ColoredBox(
      color: c.surface,
      child: SizedBox(
        height: Space.u48 + Space.u8,
        child: ListView.separated(
          key: const ValueKey<String>('gallery-chips'),
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u12,
            Space.u4,
            Space.u12,
            Space.u8,
          ),
          itemCount: tabs.length,
          separatorBuilder: (_, __) => const SizedBox(width: Space.u8),
          itemBuilder: (BuildContext context, int i) {
            final spec = tabs[i];
            final selected = i == index;
            return Material(
              color: selected
                  ? c.accentGold.withValues(alpha: Opacities.a16)
                  : Colors.transparent, // design-lint: ok
              // كبسولة: تبويب/شيب في المعرض، مش زرار نص (قاعدة الاستدارة:
              // 12 للأزرار اللي بتحمل نص، وكبسولة للأيقونة والشيبس والحبوب).
              shape: StadiumBorder(
                side: BorderSide(
                  color: selected ? c.accentGold : c.border,
                  width: context.sizes.borderWidth,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: ValueKey<String>('gallery-chip-${spec.kind.name}'),
                onTap: () => onSelected(i),
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    Space.u12,
                    Space.u6,
                    Space.u12,
                    Space.u6,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        spec.icon,
                        size: context.sizes.iconSm,
                        color: selected ? c.accentGold : c.textSecondary,
                      ),
                      const SizedBox(width: Space.u6),
                      Text(
                        spec.label,
                        style: context.typography.button.copyWith(
                          color: selected ? c.accentGold : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _GalleryTabSpec {
  const _GalleryTabSpec(this.kind, this.label, this.icon);

  final GalleryKind kind;
  final String label;
  final IconData icon;
}

/// تبويب واحد: بيحمّل صفحاته بنفسه وبيعيد المحاولة لو الشبكة فشلت.
class _GalleryTab extends StatefulWidget {
  const _GalleryTab({
    super.key,
    required this.repository,
    required this.chatId,
    required this.kind,
    this.sort = GallerySort.newest,
    this.onItems,
    this.selecting = false,
    this.selectedIds = const <String>{},
    this.onToggleSelected,
    this.reloadToken = 0,
  });

  final ChatRepository repository;
  final String chatId;
  final GalleryKind kind;

  /// ترتيب العناصر — بيتغيّر من قائمة «ترتيب بحسب» في الهيدر.
  final GallerySort sort;

  /// آخر عناصر محمّلة — الشاشة الأم بتستخدمها للمشاركة/الحذف.
  final ValueChanged<List<ChatMessage>>? onItems;
  final bool selecting;
  final Set<String> selectedIds;
  final ValueChanged<String>? onToggleSelected;
  final int reloadToken;

  @override
  State<_GalleryTab> createState() => _GalleryTabState();
}

class _GalleryTabState extends State<_GalleryTab>
    with AutomaticKeepAliveClientMixin {
  static const int _pageSize = 60;

  /// التحميل المسبق: بندور الصفحة اللي بعدها لما يفضل في الشاشة أقل من
  /// شاشتين تمرير، ولو المستخدم وصل لآخر ٦ عناصر محمّلة. المقاسين مع
  /// بعض عشان الترقيم ما يعلقش على فيزياء تمرير مختلفة (أندرويد/آيفون/ويب).
  static const double _prefetchScreens = 2;

  /// عدد العناصر الأخيرة اللي بتفعّل طلب الصفحة الجاية من غير انتظار التمرير.
  static const int _prefetchItems = 6;

  final ScrollController _scroll = ScrollController();
  final List<ChatMessage> _items = <ChatMessage>[];

  /// لينكات الملفات الموقّعة اللي اتجهّزت قبل اللمسة.
  ///
  /// على الويب `window.open` لازم يجي **متزامن** مع اللمسة: أي `await`
  /// قبله (زي جلب اللينك الموقّع) بيخلي المتصفح يفتح تاب فاضي أو يمنع
  /// التنقّل. فبنجهّز اللينك على نزول الصباع، والفتح بيبقى من الكاش.
  final Map<String, String> _signedUrls = <String, String>{};
  final Set<String> _signedInFlight = <String>{};

  void _prefetchSignedUrl(String? path) {
    if (path == null || path.isEmpty) return;
    if (_signedUrls.containsKey(path) || !_signedInFlight.add(path)) return;
    unawaited(() async {
      try {
        final url = await MediaService.instance.signedUrl(path);
        if (url != null && url.isNotEmpty && mounted) {
          _signedUrls[path] = url;
        }
      } finally {
        _signedInFlight.remove(path);
      }
    }());
  }

  int _total = 0;
  bool _loading = false;
  bool _firstLoad = true;
  bool _failed = false;

  /// طلب إعادة قراءة اتطلب وانت في وسط تحميل — بيتنفّذ أول ما التحميل يخلص.
  bool _reloadAfterLoad = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_maybeLoadMore);
    _load(reset: true);
  }

  @override
  void didUpdateWidget(_GalleryTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reloadToken != oldWidget.reloadToken) {
      _load(reset: true);
    }
    // الترتيب اتغيّر: الصفحة الأولى بتتقرا من جديد بالترتيب الجديد. من غير
    // السطر ده كانت القائمة بتتغيّر والعلامة بس، والشبكة تفضل زي ما هي.
    if (widget.sort != oldWidget.sort) {
      _load(reset: true);
    }
  }

  @override
  void dispose() {
    _scroll.removeListener(_maybeLoadMore);
    _scroll.dispose();
    super.dispose();
  }

  void _maybeLoadMore() {
    if (!_scroll.hasClients || _loading) return;
    if (_items.length >= _total) return;
    final position = _scroll.position;
    if (position.extentAfter <= position.viewportDimension * _prefetchScreens) {
      _load(reset: false);
    }
  }

  /// نفس الطلب بس من مكان العنصر نفسه: أول ما آخر [_prefetchItems] عنصر
  /// يتبني، بنطلب الصفحة اللي بعدها. ده بيمسك الحالة اللي فيزياء التمرير
  /// فيها بتوقف قبل آخر نقطة (أو التمرير بيحصل بزرار مش بسحب).
  void _prefetchFromIndex(int index) {
    if (index < _items.length - _prefetchItems) return;
    if (_loading || _items.length >= _total) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _loading) return;
      if (_items.length >= _total) return;
      _load(reset: false);
    });
  }

  Future<void> _load({required bool reset}) async {
    if (_loading) {
      // طلب شغّال والترتيب/التحديث اتغيّر في النص: الطلب الحالي هيرجع بترتيب
      // قديم، فبنتجاهله ونعيد من الأول بعد ما يخلص. من غير السطر ده كان
      // المستخدم يختار «الأقدم» وما يحصلش حاجة لما يختار بسرعة.
      if (reset) _reloadAfterLoad = true;
      return;
    }
    setState(() {
      _loading = true;
      if (reset) _failed = false;
    });
    try {
      final page = await widget.repository.loadGallery(
        chatId: widget.chatId,
        kind: widget.kind,
        sort: widget.sort,
        offset: reset ? 0 : _items.length,
        limit: _pageSize,
        // أول صفحة من غير cursor، والباقي «اللي قبل آخر seq شفناه».
        //
        // «الأقدم» بيمشي في الاتجاه التاني فبياخد «اللي بعد آخر seq»،
        // و«الأكبر» مالوش cursor (الحجم مش فريد) فبيترقّم بالإزاحة.
        beforeSeq: widget.sort == GallerySort.newest && !reset && _items.isNotEmpty
            ? _items.last.seq
            : null,
        afterSeq: widget.sort == GallerySort.oldest && !reset && _items.isNotEmpty
            ? _items.last.seq
            : null,
      );
      if (!mounted) return;
      setState(() {
        if (reset) _items.clear();
        // حزام أمان فوق الـcursor: العنصر اللي اتضاف مرتين مايتكررش.
        final known = <String>{for (final m in _items) m.id};
        for (final item in page.items) {
          if (known.add(item.id)) _items.add(item);
        }
        _total = page.total;
        _loading = false;
        _firstLoad = false;
      });
      widget.onItems?.call(List<ChatMessage>.unmodifiable(_items));
      if (_reloadAfterLoad) {
        _reloadAfterLoad = false;
        await _load(reset: true);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _firstLoad = false;
        _failed = true;
      });
      if (_reloadAfterLoad) {
        _reloadAfterLoad = false;
        await _load(reset: true);
      }
    }
  }

  bool get _isGrid =>
      widget.kind == GalleryKind.image ||
      widget.kind == GalleryKind.video ||
      widget.kind == GalleryKind.link ||
      widget.kind == GalleryKind.sticker;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_firstLoad) {
      return _isGrid ? const _GallerySkeletonGrid() : const _GallerySkeletonRows();
    }
    if (_items.isEmpty) {
      return _EmptyGallery(kind: widget.kind, failed: _failed, onRetry: () => _load(reset: true));
    }
    return _isGrid ? _buildGrid(context) : _buildList(context);
  }

  Widget _buildGrid(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Layout.webBreakpointWide;
    final columns = wide ? 5 : 3;
    // تجميع باليوم زي واتساب: الشبكة مش صف واحد طويل — كل يوم بعنوانه.
    // `_items` مرتبة من الأحدث، فالمجموعات بتطلع بالترتيب من غير فرز تاني.
    final groups = <String, List<int>>{};
    for (var index = 0; index < _items.length; index++) {
      final label = gallerySectionLabel(_items[index].createdAt, now: debugDisplayNow);
      groups.putIfAbsent(label, () => <int>[]).add(index);
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: <Widget>[
        for (int g = 0; g < groups.length; g++) ...<Widget>[
          SliverToBoxAdapter(
            child: _DayHeader(
              label: groups.keys.elementAt(g),
              first: g == 0,
            ),
          ),
          SliverPadding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              Space.u2,
              0,
              Space.u2,
              Space.u2,
            ),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: columns,
                mainAxisSpacing: Space.u2,
                crossAxisSpacing: Space.u2,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, position) =>
                    _tile(context, groups.values.elementAt(g)[position]),
                childCount: groups.values.elementAt(g).length,
              ),
            ),
          ),
        ],
        if (_loading)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(Space.u16),
              child: Center(child: CircularProgressIndicator()),
            ),
          ),
      ],
    );
  }

  /// بلاطة واحدة في الشبكة. فُصلت عن الـbuilder عشان مجموعات اليوم تقدر
  /// تنده عليها بفهرسها العام (الـprefetch بيعتمد على الفهرس في القايمة كلها).
  Widget _tile(BuildContext context, int index) {
    _prefetchFromIndex(index);
    final message = _items[index];
    if (widget.kind == GalleryKind.link) return _linkTile(context, message);
    final selected = widget.selectedIds.contains(message.id);
    // المصغّرة لو موجودة، وإلا مسار الملف نفسه. الصورة بقى ليها مصغّرة
    // وقت الإرسال، فبلاطتها بتعرض المصغّرة (بضعة كيلوبايت) والأصل مش
    // بيتنزّل غير لما المستخدم يفتحها.
    final String? thumbPath =
        message.thumbnailPath ?? message.attachmentPath;
    // المصغّرة الحقيقية بس هي اللي بتتنزّل من غير دوس (بضعة كيلوبايت).
    // لو مفيش مصغّرة (صور قديمة قبل ما نتولّدها وقت الإرسال)، مسار البلاطة
    // هو الملف الأصلي — تنزيله من غير دوس يخالف القاعدة، فبيفضل مستني الدوس.
    final bool realThumb = thumbPath != message.attachmentPath;
    return GestureDetector(
      key: ValueKey<String>('media-tile-${message.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.selecting
          ? () => widget.onToggleSelected?.call(message.id)
          : () => _open(context, message, _imagesWithPath()),
      onLongPress: () => widget.onToggleSelected?.call(message.id),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.r4),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (thumbPath == null)
              ColoredBox(
                color: context.colors.card,
                child: Icon(
                  Icons.broken_image_outlined,
                  color: context.colors.textDisabled,
                ),
              )
            // الملصق مساره أصل مدمج (`assets/stickers/…`) مش ملف على
            // التخزين/الشبكة. `CachedMediaImage` بتحاول تجيبه من التخزين،
            // فبتفشل دايمًا — عشان كده تاب «ملصقات» كان بيقول «تعذّر
            // التحميل» وإعادة المحاولة بتفشل لنفس السبب. بنرسمه زي فقاعة
            // الملصق في الشات بالظبط: `assetDecoded` من الأصول.
            else if (thumbPath.startsWith('assets/'))
              LayoutBuilder(
                builder: (context, tile) => Image(
                  image: assetDecoded(
                    thumbPath,
                    logicalWidth: tile.maxWidth,
                    logicalHeight: tile.maxHeight,
                    devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
                  ),
                  width: tile.maxWidth,
                  height: tile.maxHeight,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => ColoredBox(
                    color: context.colors.card,
                    child: Icon(
                      Icons.broken_image_outlined,
                      color: context.colors.textDisabled,
                    ),
                  ),
                ),
              )
            else
              LayoutBuilder(
                builder: (context, tile) => CachedMediaImage(
                  path: thumbPath,
                  width: tile.maxWidth,
                  height: tile.maxHeight,
                  fit: BoxFit.cover,
                  alwaysLoad: realThumb,
                ),
              ),
            if (message.isVideo) ...<Widget>[
              // زر تشغيل في نص المصغّرة: من غيره الفيديو كان بيتفرّق عن
              // الصورة بالمدة بس، والمستخدم مش عارف إنه بيتشغّل.
              Center(
                child: Container(
                  key: ValueKey<String>('video-play-${message.id}'),
                  width: Space.u48,
                  height: Space.u48,
                  decoration: BoxDecoration(
                    color: context.colors.mediaScrim,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: context.colors.onMedia,
                    size: context.sizes.iconXl,
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.bottomStart,
                child: Padding(
                  padding: const EdgeInsets.all(Space.u4),
                  child: _VideoBadge(seconds: message.videoSeconds),
                ),
              ),
            ],
            if (widget.selecting) ...<Widget>[
              ColoredBox(
                color: selected
                    ? context.colors.mediaScrim
                    : context.colors.mediaScrim.withValues(alpha: Opacities.a35),
              ),
              if (selected)
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: Padding(
                    padding: const EdgeInsets.all(Space.u4),
                    child: Icon(
                      Icons.check_circle,
                      color: context.colors.accentGold,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  /// بلاطة اللينك زي الفيديو المرجعي: نص اللينك فوق وأيقونة لينك تحت،
  /// مش صف ListTile.
  ///
  /// والضغط بيفتح اللينك فعلًا — قبل كده `_open` كانت بترجع على طول لأن
  /// اللينك ملهوش `attachmentPath`، فالبلاطة كانت ميتة.
  Widget _linkTile(BuildContext context, ChatMessage message) {
    final c = context.colors;
    final bool selected = widget.selectedIds.contains(message.id);
    final String raw = message.content.trim();
    return GestureDetector(
      key: ValueKey<String>('media-tile-${message.id}'),
      behavior: HitTestBehavior.opaque,
      onTap: widget.selecting
          ? () => widget.onToggleSelected?.call(message.id)
          : () => _openLink(message),
      onLongPress: () => widget.onToggleSelected?.call(message.id),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.r4),
        child: ColoredBox(
          color: c.card,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(Space.u8),
                // اللينك بيتقري من الشمال لليمين حتى في واجهة RTL.
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Align(
                    alignment: AlignmentDirectional.topStart,
                    child: Text(
                      raw,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: context.typography.meta.copyWith(
                        color: c.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: AlignmentDirectional.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.all(Space.u4),
                  child: Icon(
                    Icons.link_rounded,
                    size: context.sizes.iconSm,
                    color: c.textSecondary,
                  ),
                ),
              ),
              if (widget.selecting) ...<Widget>[
                ColoredBox(
                  color: selected
                      ? c.mediaScrim
                      : c.mediaScrim.withValues(alpha: Opacities.a35),
                ),
                if (selected)
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Padding(
                      padding: const EdgeInsets.all(Space.u4),
                      child: Icon(Icons.check_circle, color: c.accentGold),
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// فتح لينك من المعرض: نفس لينك الرسالة نفسه، من غير مسار مرفق.
  Future<void> _openLink(ChatMessage message) async {
    // نص الرسالة ممكن يكون أي scheme؛ بنسمح بـhttp/https بس.
    final Uri? uri = externalHttpUri(message.content);
    if (uri == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('اللينك مش صالح')));
      return;
    }
    try {
      final bool opened =
          await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('مش قادر أفتح اللينك')));
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('مش قادر أفتح اللينك')));
    }
  }

  /// صور المعرض اللي ليها مسار مرفق — بتتحسب لحظة الفتح بس.
  ///
  /// كانت بتتحسب في أول `_buildGrid` مع كل بناء: لفّة على كل عناصر
  /// المعرض المحمّلة وقايمة جديدة كل مرة، عشان قيمة مش مستخدمة غير لما
  /// المستخدم يدوس على بلاطة.
  List<ChatMessage> _imagesWithPath() => _items
      .where((m) => m.attachmentPath != null)
      .toList(growable: false);

  Widget _buildList(BuildContext context) {
    // Material بدل ColoredBox: ListTile بيرسم خلفيته وripple على أقرب
    // Material، والـColoredBox بيخفيهم (وتطبع تحذير في التست).
    return Material(
      color: context.colors.card,
      child: ListView.separated(
      controller: _scroll,
      itemCount: _items.length + (_loading ? 1 : 0),
      separatorBuilder: (context, index) => Divider(
        height: context.sizes.dividerThickness,
        color: context.colors.border,
      ),
      itemBuilder: (context, index) {
        if (index >= _items.length) {
          return Padding(
            padding: EdgeInsets.all(context.spacing.lg),
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        _prefetchFromIndex(index);
        final message = _items[index];
        return Listener(
          // تجهيز اللينك على نزول الصباع: الفتح نفسه لازم يبقى متزامن مع
          // الضغط، وإلا المتصفح بيمنع التنقّل على الويب.
          onPointerDown: (_) => _prefetchSignedUrl(message.attachmentPath),
          child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: Sizes.listTileMinHeight - Space.u12,
          ),
          child: ListTile(
          leading: Icon(_iconFor(widget.kind), color: context.colors.textSecondary),
          title: Text(
            _titleFor(message),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.bodyMedium,
          ),
          subtitle: Text(
            _subtitleFor(message),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.typography.meta,
          ),
          onTap: () => _open(context, message, const <ChatMessage>[]),
          ),
          ),
        );
      },
      ),
    );
  }

  String _titleFor(ChatMessage message) {
    switch (widget.kind) {
      case GalleryKind.link:
        return message.content.trim();
      case GalleryKind.voice:
        return 'رسالة صوتية · ${Ar.number(message.voiceSeconds)} ث';
      case GalleryKind.file:
        return message.attachmentName ?? message.content.trim();
      case GalleryKind.image:
      case GalleryKind.video:
      case GalleryKind.sticker:
        return message.attachmentName ?? 'وسائط';
    }
  }

  String _subtitleFor(ChatMessage message) {
    final parts = <String>[];
    final size = message.attachmentSize;
    if (size > 0) parts.add(_humanSize(size));
    parts.add(_dateLabel(message.createdAt));
    return parts.join(' · ');
  }

  String _dateLabel(DateTime at) {
    final local = at.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    return Ar.digits('$day/$month/${local.year}');
  }

  String _humanSize(int bytes) {
    if (bytes < 1024) return '${Ar.number(bytes)} بايت';
    if (bytes < 1024 * 1024) {
      return '${Ar.digits((bytes / 1024).toStringAsFixed(0))} ك.ب';
    }
    return '${Ar.digits((bytes / (1024 * 1024)).toStringAsFixed(1))} م.ب';
  }

  IconData _iconFor(GalleryKind kind) {
    switch (kind) {
      case GalleryKind.link:
        return Icons.link_rounded;
      case GalleryKind.voice:
        return Icons.graphic_eq_rounded;
      case GalleryKind.sticker:
        return Icons.emoji_emotions_outlined;
      case GalleryKind.file:
        return Icons.insert_drive_file_outlined;
      case GalleryKind.image:
        return Icons.photo_outlined;
      case GalleryKind.video:
        return Icons.videocam_outlined;
    }
  }

  /// فتح العنصر: صور بفتحها العارض (وتقدر تمر بين الصور)، فيديو بمشغّله،
  /// وأي حاجة تانية بتفتح من لينك موقّع زي الشات.
  Future<void> _open(
    BuildContext context,
    ChatMessage message,
    List<ChatMessage> images,
  ) async {
    if (message.isImage && images.isNotEmpty) {
      final start = images.indexWhere((m) => m.id == message.id);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => MediaViewer(
            initialIndex: start < 0 ? 0 : start,
            items: <MediaViewerItem>[
              for (final m in images)
                MediaViewerItem(
                  path: m.attachmentPath!,
                  // نفس مصغّرة الشبكة: العارض بيعرضها فورًا بدل سبينر.
                  thumbPath: m.thumbnailPath,
                  width: (m.metadata?['width'] as num?)?.toDouble(),
                  height: (m.metadata?['height'] as num?)?.toDouble(),
                  // مرجع الرسالة: من غيره العارض مش عارف هو بيعرض أنهي
                  // رسالة، فميقدرش يعمل عليها نجمة/تحويل/حذف.
                  message: m,
                ),
            ],
            // اللينك الموقّع: على الويب العارض مش بيعرف يجيب الملف من غير
            // resolver — كان بيفضل سبينر، و«تحميل» بيرجّع «مش قادر أنزّل
            // الصورة». نفس اللي chat_screen بيعمله بالحرف.
            resolveUrl: kIsWeb ? MediaService.instance.signedUrl : null,
            // نجمة العارض موصّلة بالريبو من هنا. التحويل والحذف بيتركّبوا
            // لما أزرار الفريم توصل (البند ٥) — نفس التوقيع.
            // الرسالة نفسها مش شايلة علامة «محفوظة» (النجمة حالة في الريبو
            // مش حقل في الرسالة)، فالتوجل بيقرأ الحالة من الريبو وقت
            // الضغط: موجودة = نشيلها، مش موجودة = نحطها.
            onStar: (ChatMessage m) async {
              try {
                final List<ChatMessage> saved =
                    await widget.repository.myStarredMessages();
                if (saved.any((ChatMessage s) => s.id == m.id)) {
                  await widget.repository.unstarMessage(m.id);
                } else {
                  await widget.repository.starMessage(m.id);
                }
                return true;
              } on Object catch (e) {
                debugPrint('viewer star failed: $e');
                return false;
              }
            },
          ),
        ),
      );
      return;
    }
    if (message.isVideo) {
      // نفس مشغّل العارض اللي الصور بتفتحه — قبل كده كان فيديو المعرض
      // بيفتح مشغّل تاني أبسط من اللي في العارض نفسه.
      await openVideoViewer(context, message);
      return;
    }
    final path = message.attachmentPath;
    if (path == null) return;
    // من الكاش لو اتجهّز على نزول الصباع (متزامن مع اللمسة على الويب).
    final url =
        _signedUrls[path] ?? await MediaService.instance.signedUrl(path);
    final uri = externalHttpUri(url);
    if (uri == null) return;
    if (!context.mounted) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('مش قادر أفتح الملف')));
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('مش قادر أفتح الملف')));
    }
  }
}

/// شارة مدة الفيديو على المصغّرة.
/// عنوان اليوم فوق مجموعته في شبكة الوسائط.
class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, this.first = false});

  final String label;

  /// أول مجموعة في الشاشة: من غير فاصل فوقها.
  final bool first;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (!first)
          Divider(
            height: context.sizes.dividerThickness,
            thickness: context.sizes.dividerThickness,
            color: context.colors.border,
          ),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(
            Space.u12,
            Space.u12,
            Space.u12,
            Space.u4,
          ),
          child: Text(
            label,
            style: context.typography.meta.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        ),
      ],
    );
  }
}

class _VideoBadge extends StatelessWidget {
  const _VideoBadge({required this.seconds});

  final int seconds;

  @override
  Widget build(BuildContext context) {
    if (seconds <= 0) return const SizedBox.shrink();
    final minutes = seconds ~/ 60;
    final rest = (seconds % 60).toString().padLeft(2, '0');
    // ارتفاع الشارة من الـAPK: أوفرلاي البلاطة `@dimen 0x7f070f24 = 32dp`
    // (res/layout/APKTOOL_RENAMED_0x7f0e16c7.xml). كانت ≈20dp بحشوة 2+2.
    return Container(
      key: const ValueKey<String>('video-badge'),
      height: Space.u32,
      alignment: Alignment.center,
      padding: EdgeInsets.symmetric(horizontal: context.spacing.xs),
      decoration: BoxDecoration(
        color: context.colors.mediaScrim,
        borderRadius: BorderRadius.circular(context.radii.xs),
      ),
      child: Text(
        Ar.digits('$minutes:$rest'),
        style: digitText(
          context.typography.badge.copyWith(color: context.colors.onMedia),
        ),
      ),
    );
  }
}

/// سكيليتون الشبكة: بلاطات بلون [AppColors.skeletonBase] بنفس مقاسات الشبكة.
class _GallerySkeletonGrid extends StatelessWidget {
  const _GallerySkeletonGrid();

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= Layout.webBreakpointWide;
    return GridView.builder(
      padding: const EdgeInsets.all(Space.u2),
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: wide ? 5 : 3,
        mainAxisSpacing: Space.u2,
        crossAxisSpacing: Space.u2,
      ),
      itemCount: wide ? 15 : 9,
      itemBuilder: (context, index) => DecoratedBox(
        decoration: BoxDecoration(
          color: context.colors.skeletonBase,
          borderRadius: BorderRadius.circular(Radii.r4),
        ),
      ),
    );
  }
}

/// سكيليتون صفوف الملفات.
class _GallerySkeletonRows extends StatelessWidget {
  const _GallerySkeletonRows();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 6,
      separatorBuilder: (context, index) => Divider(
        height: context.sizes.dividerThickness,
        color: context.colors.border,
      ),
      itemBuilder: (context, index) => Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.u16,
          vertical: Space.u12,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: context.sizes.avatarSm,
              height: context.sizes.avatarSm,
              decoration: BoxDecoration(
                color: context.colors.skeletonBase,
                borderRadius: BorderRadius.circular(Radii.r8),
              ),
            ),
            const SizedBox(width: Space.u12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Container(
                    height: Space.u12,
                    decoration: BoxDecoration(
                      color: context.colors.skeletonBase,
                      borderRadius: BorderRadius.circular(Radii.r8),
                    ),
                  ),
                  const SizedBox(height: Space.u8),
                  FractionallySizedBox(
                    widthFactor: 0.4,
                    child: Container(
                      height: Space.u8,
                      decoration: BoxDecoration(
                        color: context.colors.skeletonBase,
                        borderRadius: BorderRadius.circular(Radii.r8),
                      ),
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

/// حالة فاضية أو فشل تحميل — بنفس لغة باقي الشاشات.
class _EmptyGallery extends StatelessWidget {
  const _EmptyGallery({
    required this.kind,
    required this.failed,
    required this.onRetry,
  });

  final GalleryKind kind;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final text = failed
        ? 'مش قادر أجيب العناصر'
        : switch (kind) {
            GalleryKind.image => 'مفيش صور في المحادثة دي',
            GalleryKind.video => 'مفيش فيديو في المحادثة دي',
            GalleryKind.file => 'مفيش ملفات في المحادثة دي',
            GalleryKind.link => 'مفيش روابط في المحادثة دي',
            GalleryKind.voice => 'مفيش رسايل صوتية في المحادثة دي',
            GalleryKind.sticker => 'مفيش ملصقات في المحادثة دي',
          };
    final icon = failed
        ? Icons.cloud_off_rounded
        : switch (kind) {
            GalleryKind.image || GalleryKind.video => Icons.photo_library_outlined,
            GalleryKind.file => Icons.insert_drive_file_outlined,
            GalleryKind.link => Icons.link_rounded,
            GalleryKind.voice => Icons.graphic_eq_rounded,
            GalleryKind.sticker => Icons.emoji_emotions_outlined,
          };
    return AppEmptyState(
      icon: icon,
      title: text,
      description: failed
          ? 'اتأكد من الاتصال وجرّب تاني.'
          : 'أي حاجة تتبعت في المحادثة دي هتظهر هنا.',
      actionLabel: failed ? 'جرّب تاني' : null,
      onAction: failed ? onRetry : null,
      isError: failed,
    );
  }
}

