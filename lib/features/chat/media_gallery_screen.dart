import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/chat_repository.dart';
import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../data/models/message.dart';
import '../../design/numerals.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../settings/settings_widgets.dart';
import '../../widgets/app_empty_state.dart';
import '../../widgets/design/app_header.dart';
import 'media_io_stub.dart'
    if (dart.library.html) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import 'cached_media_image.dart';
import 'media_viewer.dart';
import 'video_player_screen.dart';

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
  static const List<_GalleryTabSpec> _tabs = <_GalleryTabSpec>[
    _GalleryTabSpec(GalleryKind.image, 'صور', Icons.photo_outlined),
    _GalleryTabSpec(GalleryKind.video, 'فيديو', Icons.videocam_outlined),
    _GalleryTabSpec(GalleryKind.file, 'ملفات', Icons.insert_drive_file_outlined),
    _GalleryTabSpec(GalleryKind.link, 'روابط', Icons.link_rounded),
    _GalleryTabSpec(GalleryKind.voice, 'صوت', Icons.mic_none_rounded),
  ];

  late final TabController _tabsController =
      TabController(length: _tabs.length, vsync: this);

  /// عدد كل تبويب لما يوصف من أول تحميل — بيظهر جنب اسم التبويب.
  final Map<GalleryKind, int> _counts = <GalleryKind, int>{};

  /// وضع التحديد مملوك للشاشة الأم: الشريط العلوي هو اللي بيتحول، والتبويب
  /// بيقرأ منه ويعرض العلامات. لو التبويب كان مالك الحالة، الشريط كان لازم
  /// يسمع له — وده اللي بيكسر لما المستخدم يتنقل بين التبويبات.
  final Set<String> _selected = <String>{};

  /// العناصر المحمّلة في كل تبويب (بترفعها التبويبات) — المشاركة محتاجة
  /// مسار الملف، والمسار مش موجود في الـid.
  final Map<GalleryKind, List<ChatMessage>> _loaded =
      <GalleryKind, List<ChatMessage>>{};

  /// بيزيد لما الحذف يخلص: كل تبويب بيعيد القراءة.
  int _reloadToken = 0;

  bool get _selecting => _selected.isNotEmpty;

  void _clearSelection() => setState(_selected.clear);

  void _toggleSelected(String id) {
    setState(() {
      if (!_selected.remove(id)) _selected.add(id);
    });
  }

  ChatMessage? get _firstSelected {
    for (final entry in _loaded.entries) {
      for (final message in entry.value) {
        if (_selected.contains(message.id)) return message;
      }
    }
    return null;
  }

  void _toast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _shareSelected() async {
    final path = _firstSelected?.attachmentPath;
    if (path == null) {
      _toast('مش قادر أجهّز الملف — اتأكد إنه اتحمّل وجرّب تاني');
      return;
    }
    final file = await MediaCache.instance.get(path);
    if (!mounted) return;
    if (file == null) {
      _toast('مش قادر أجهّز الملف — اتأكد إنه اتحمّل وجرّب تاني');
      return;
    }
    final ok = await media_io.shareMedia(
      url: null,
      filePath: file.path,
      fileName: path.split('/').last,
    );
    if (!mounted || ok) return;
    _toast('مش قادر أشارك الملف');
  }

  Future<void> _deleteSelected() async {
    final ids = _selected.toList(growable: false);
    if (ids.isEmpty) return;
    try {
      for (final id in ids) {
        await widget.repository
            .deleteMessage(chatId: widget.chatId, messageId: id);
      }
    } catch (_) {
      if (mounted) _toast('مش قادر أحذف — جرّب تاني');
      return;
    }
    if (!mounted) return;
    setState(() {
      _selected.clear();
      _reloadToken++;
    });
    _toast('اتحذف');
  }

  @override
  void dispose() {
    _tabsController.dispose();
    super.dispose();
  }

  void _onTotal(GalleryKind kind, int total) {
    if (_counts[kind] == total) return;
    setState(() => _counts[kind] = total);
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
          : const SettingsAppBar('الوسائط والملفات'),
      body: Column(
        children: <Widget>[
          Material(
            color: context.colors.surface,
            child: SizedBox(
              height: Space.u48,
              child: TabBar(
              controller: _tabsController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              indicatorColor: context.colors.accentGold,
              indicatorWeight: Sizes.progressBarHeight,
              // هامش التبويب مضغوط عشان الخمسة يدخلوا في 412 من غير ما
              // آخر تاب يتقص من نصه؛ على 320 بيفضل سكرول زي ما هو.
              labelPadding: const EdgeInsets.symmetric(
                horizontal: Space.u8,
              ),
              labelColor: context.colors.accentGold,
              unselectedLabelColor: context.colors.textSecondary,
              labelStyle: context.typography.button,
              tabs: <Widget>[
                for (final spec in _tabs)
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(spec.icon, size: context.sizes.iconSm),
                        SizedBox(width: context.spacing.xs),
                        Text(
                          _counts[spec.kind] == null
                              ? spec.label
                              : '${spec.label} ${Ar.number(_counts[spec.kind]!)}',
                        ),
                      ],
                    ),
                  ),
              ],
              ),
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
                    onTotal: (total) => _onTotal(spec.kind, total),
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
    required this.onTotal,
    this.onItems,
    this.selecting = false,
    this.selectedIds = const <String>{},
    this.onToggleSelected,
    this.reloadToken = 0,
  });

  final ChatRepository repository;
  final String chatId;
  final GalleryKind kind;
  final ValueChanged<int> onTotal;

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

  int _total = 0;
  bool _loading = false;
  bool _firstLoad = true;
  bool _failed = false;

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
    if (_loading) return;
    setState(() {
      _loading = true;
      if (reset) _failed = false;
    });
    try {
      final page = await widget.repository.loadGallery(
        chatId: widget.chatId,
        kind: widget.kind,
        offset: reset ? 0 : _items.length,
        limit: _pageSize,
        // أول صفحة من غير cursor، والباقي «اللي قبل آخر seq شفناه».
        beforeSeq: reset || _items.isEmpty ? null : _items.last.seq,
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
      widget.onTotal(page.total);
      widget.onItems?.call(List<ChatMessage>.unmodifiable(_items));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _firstLoad = false;
        _failed = true;
      });
    }
  }

  bool get _isGrid =>
      widget.kind == GalleryKind.image || widget.kind == GalleryKind.video;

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
      final label = Ar.dayLabel(_items[index].createdAt.toLocal());
      groups.putIfAbsent(label, () => <int>[]).add(index);
    }
    return CustomScrollView(
      controller: _scroll,
      slivers: <Widget>[
        for (final entry in groups.entries) ...<Widget>[
          SliverToBoxAdapter(child: _DayHeader(label: entry.key)),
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
                (context, position) => _tile(context, entry.value[position]),
                childCount: entry.value.length,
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
    final selected = widget.selectedIds.contains(message.id);
    final thumbPath = message.isVideo
        ? (message.thumbnailPath ?? message.attachmentPath)
        : message.attachmentPath;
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
            else
              LayoutBuilder(
                builder: (context, tile) => CachedMediaImage(
                  path: thumbPath,
                  width: tile.maxWidth,
                  height: tile.maxHeight,
                  fit: BoxFit.cover,
                ),
              ),
            if (message.isVideo)
              Align(
                alignment: AlignmentDirectional.bottomStart,
                child: Padding(
                  padding: const EdgeInsets.all(Space.u4),
                  child: _VideoBadge(seconds: message.videoSeconds),
                ),
              ),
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
        return ConstrainedBox(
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
      await showVideoPlayer(context, message);
      return;
    }
    final path = message.attachmentPath;
    if (path == null) return;
    final url = await MediaService.instance.signedUrl(path);
    final uri = url == null ? null : Uri.tryParse(url);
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
  const _DayHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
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
        style: context.typography.badge.copyWith(color: context.colors.onMedia),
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
          };
    final icon = failed
        ? Icons.cloud_off_rounded
        : switch (kind) {
            GalleryKind.image || GalleryKind.video => Icons.photo_library_outlined,
            GalleryKind.file => Icons.insert_drive_file_outlined,
            GalleryKind.link => Icons.link_rounded,
            GalleryKind.voice => Icons.graphic_eq_rounded,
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

