import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/models/app_user.dart';
import '../../data/models/status.dart';
import '../../data/status_mute_store.dart';
import '../../data/status_repository.dart';
import 'status_composer_screen.dart';
import 'status_image.dart';
import 'status_ring.dart';
import 'status_tokens.dart';
import 'status_viewer_screen.dart';
import '../../theme/app_theme.dart';

/// شريط الحالات فوق قائمة المحادثات.
///
/// الترتيب من اليمين لليسار: «إضافة حالة»/«حالتي» مثبّت أول واحد، وبعده
/// غير المقروء (الأحدث الأول)، وبعده المقروء (الأحدث الأول)، وآخر حاجة
/// المكتومين بعد فاصل رأسي.
class StatusTray extends StatefulWidget {
  const StatusTray({
    super.key,
    required this.repository,
    required this.me,
    this.refreshTick = 0,
    this.now,
    this.muteStore,
    this.avatarImages,
  });

  final StatusRepository repository;
  final AppUser me;
  final int refreshTick;
  final DateTime Function()? now;

  /// للاختبارات: مخزن كتم في الذاكرة.
  final StatusMuteStore? muteStore;

  /// للقطات والاختبارات: صور أفاتار جاهزة بالـid، بدل تحميلها من الشبكة.
  final Map<String, ImageProvider>? avatarImages;

  @override
  State<StatusTray> createState() => StatusTrayState();
}

class StatusTrayState extends State<StatusTray> {
  StatusFeed _feed = const StatusFeed.empty();
  Set<String> _muted = <String>{};
  bool _loading = true;
  String? _error;
  Timer? _cleanupTimer;

  late final StatusMuteStore _muteStore = widget.muteStore ?? StatusMuteStore();

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    unawaited(_cleanup());
    _cleanupTimer = Timer.periodic(const Duration(hours: 1), (_) {
      unawaited(_cleanup());
    });
  }

  @override
  void didUpdateWidget(StatusTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      unawaited(_load(silent: true));
    }
  }

  @override
  void dispose() {
    _cleanupTimer?.cancel();
    super.dispose();
  }

  Future<void> _cleanup() async {
    try {
      await widget.repository.cleanupExpired();
    } catch (_) {}
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final feed = await widget.repository.loadFeed();
      // الكتم محلي ومش حرج: لو التخزين مش متاح (اختبار، جهاز جديد) الشريط
      // بيتعرض عادي من غير انتظار.
      var muted = <String>{};
      try {
        muted = await _muteStore.load().timeout(const Duration(milliseconds: 500)); // design-lint: ok (timeout تخزين)
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _muted = muted;
        _error = null;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الحالات';
      });
    }
  }

  Future<void> reload() => _load(silent: true);

  /// مجموعات مرتبة: غير مقروء، مقروء، مكتوم.
  ({
    StatusGroup? mine,
    List<StatusGroup> unread,
    List<StatusGroup> seen,
    List<StatusGroup> muted,
  }) _arranged() {
    final built = buildStatusGroups(
      items: _feed.items,
      authors: _feed.authors,
      mySeenIds: _feed.mySeenIds,
      meId: widget.me.id,
      now: _now,
    );
    final unread = <StatusGroup>[];
    final seen = <StatusGroup>[];
    final muted = <StatusGroup>[];
    for (final group in built.others) {
      if (_muted.contains(group.author.id)) {
        muted.add(group);
      } else if (group.hasUnseen) {
        unread.add(group);
      } else {
        seen.add(group);
      }
    }
    return (mine: built.mine, unread: unread, seen: seen, muted: muted);
  }

  Future<void> _openComposer() async {
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => StatusComposerScreen(repository: widget.repository),
      ),
    );
    if (published == true) await _load(silent: true);
  }

  Future<void> _openViewer(List<StatusGroup> groups, int index) async {
    if (groups.isEmpty) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => StatusViewerScreen(
          groups: groups,
          initialGroup: index,
          repository: widget.repository,
          meId: widget.me.id,
          now: widget.now,
        ),
      ),
    );
    await _load(silent: true);
  }

  Future<void> _toggleMute(StatusGroup group) async {
    final muted = await _muteStore.toggle(group.author.id);
    if (!mounted) return;
    setState(() => _muted = muted);
    final nowMuted = muted.contains(group.author.id);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4), // design-lint: ok (مدة عرض حلقة الحالة)
        content: Text(
          nowMuted
              ? 'تم كتم حالات ${group.author.displayName}'
              : 'تم إلغاء كتم حالات ${group.author.displayName}',
        ),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () => unawaited(_toggleMute(group)),
        ),
      ),
    );
  }

  Future<void> _showMiniSheet(StatusGroup group) async {
    final t = statusTokensOf(context);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: t.surfaceSheet,
      showDragHandle: true,
      builder: (context) {
        final muted = _muted.contains(group.author.id);
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: Text('عرض حالة ${group.author.displayName}'),
                onTap: () {
                  Navigator.of(context).pop();
                  final arranged = _arranged();
                  final all = <StatusGroup>[
                    ...arranged.unread,
                    ...arranged.seen,
                    ...arranged.muted,
                  ];
                  final index = all.indexWhere(
                    (g) => g.author.id == group.author.id,
                  );
                  unawaited(_openViewer(all, index < 0 ? 0 : index));
                },
              ),
              ListTile(
                leading: Icon(
                  muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
                ),
                title: Text(
                  muted
                      ? 'إلغاء كتم حالات ${group.author.displayName}'
                      : 'كتم حالات ${group.author.displayName}',
                ),
                onTap: () {
                  Navigator.of(context).pop();
                  unawaited(_toggleMute(group));
                },
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final arranged = _arranged();
    final mine = arranged.mine;
    final all = <StatusGroup>[
      ...arranged.unread,
      ...arranged.seen,
      ...arranged.muted,
    ];

    if (_error != null && _feed.isEmpty) {
      return SizedBox(
        height: 108,
        child: Center(
          child: TextButton.icon(
            onPressed: () => unawaited(_load()),
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(_error!),
          ),
        ),
      );
    }

    if (_loading && _feed.isEmpty) {
      return SizedBox(height: 108, child: _StripSkeleton(tokens: t));
    }

    final children = <Widget>[
      _MineTile(
        me: widget.me,
        avatarImage: widget.avatarImages?[widget.me.id],
        mine: mine,
        onOpen: () {
          if (mine == null) {
            unawaited(_openComposer());
          } else {
            unawaited(_openViewer(<StatusGroup>[mine], 0));
          }
        },
        onAdd: () => unawaited(_openComposer()),
      ),
      for (final group in arranged.unread)
        _PersonTile(
          group: group,
          avatarImage: widget.avatarImages?[group.author.id],
          style: StatusRingStyle.unseen,
          onTap: () => unawaited(_openViewer(all, all.indexOf(group))),
          onLongPress: () => unawaited(_showMiniSheet(group)),
        ),
      for (final group in arranged.seen)
        _PersonTile(
          group: group,
          avatarImage: widget.avatarImages?[group.author.id],
          style: StatusRingStyle.seen,
          onTap: () => unawaited(_openViewer(all, all.indexOf(group))),
          onLongPress: () => unawaited(_showMiniSheet(group)),
        ),
      if (arranged.muted.isNotEmpty)
        Container(
          width: 1,
          height: 48,
          margin: const EdgeInsets.symmetric(horizontal: 4),
          color: t.divider,
        ),
      for (final group in arranged.muted)
        _PersonTile(
          group: group,
          avatarImage: widget.avatarImages?[group.author.id],
          style: StatusRingStyle.muted,
          onTap: () => unawaited(_openViewer(all, all.indexOf(group))),
          onLongPress: () => unawaited(_showMiniSheet(group)),
        ),
    ];

    return SizedBox(
      height: 108,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        // 12 فوق + 64 حلقة + 6 فراغ + 16 اسم + 10 تحت = 108.
        padding: const EdgeInsets.only(
          top: 12,
          bottom: 10,
          left: 16,
          right: 16,
        ),
        itemCount: children.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, index) => children[index],
      ),
    );
  }
}

/// «إضافة حالة» أو «حالتي» — مثبّت في أول الشريط.
class _MineTile extends StatelessWidget {
  const _MineTile({
    required this.me,
    required this.mine,
    this.avatarImage,
    required this.onOpen,
    required this.onAdd,
  });

  final AppUser me;
  final ImageProvider? avatarImage;
  final StatusGroup? mine;
  final VoidCallback onOpen;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final group = mine;
    final latest = group?.items.isNotEmpty == true ? group!.items.last : null;
    final active = latest != null;

    return SizedBox(
      width: 68,
      // من غير حالة نشطة: أي لمسة على العنصر تفتح شاشة النشر.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? null : onAdd,
        child: Column(
        children: <Widget>[
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                GestureDetector(
                  onTap: onOpen,
                  child: _MineRing(
                    me: me,
                    avatarImage: avatarImage,
                    latest: latest,
                    style: active ? StatusRingStyle.unseen : StatusRingStyle.muted,
                  ),
                ),
                PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: GestureDetector(
                    onTap: onAdd,
                    behavior: HitTestBehavior.opaque,
                    child: SizedBox(
                      width: 32,
                      height: 32,
                      child: Center(
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: t.brandPrimary,
                            shape: BoxShape.circle,
                            border: Border.all(color: t.surfaceBg, width: 2),
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            size: 14,
                            color: t.onBrandPrimary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            active ? 'حالتي' : 'إضافة حالة',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.typography.caption.fontSize,
              height: 1.33,
              fontWeight: active ? FontWeight.w600 : FontWeight.w400,
              color: active ? t.textPrimary : t.textSecondary,
            ),
          ),
        ],
        ),
      ),
    );
  }
}

/// حلقة «حالتي»: مصغّر آخر حالة لو موجودة، وإلا أفاتاري بحلقة متقطعة.
class _MineRing extends StatelessWidget {
  const _MineRing({
    required this.me,
    required this.latest,
    required this.style,
    this.avatarImage,
  });

  final AppUser me;
  final ImageProvider? avatarImage;
  final StatusItem? latest;
  final StatusRingStyle style;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final item = latest;
    if (item == null) {
      return StatusRing(
        initial: me.initial,
        seed: me.displayName.isEmpty ? me.username : me.displayName,
        avatarUrl: me.avatarUrl,
        avatarImage: avatarImage,
        style: style,
      );
    }

    return SizedBox(
      width: 64,
      height: 64,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Positioned.fill(
            child: CustomPaint(
              painter: _ThumbRingPainter(color: t.brandPrimary),
            ),
          ),
          SizedBox(
            width: 54,
            height: 54,
            child: ClipOval(
              child: item.isImage && (item.mediaPath ?? '').isNotEmpty
                  ? StatusImage(
                      path: item.mediaPath!,
                      fit: BoxFit.cover,
                      errorWidget: _ThumbText(item: item),
                    )
                  : _ThumbText(item: item),
            ),
          ),
        ],
      ),
    );
  }
}

class _ThumbText extends StatelessWidget {
  const _ThumbText({required this.item});

  final StatusItem item;

  @override
  Widget build(BuildContext context) {
    final words = item.displayText.trim().split(RegExp(r'\s+')).take(2).join(' ');
    return ColoredBox(
      color: Color(item.backgroundColor ?? statusBackgroundColors.first),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Text(
            words,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.typography.overline.fontSize,
              height: 1.2,
              color: context.colors.onMedia,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ThumbRingPainter extends CustomPainter {
  const _ThumbRingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = color;
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      (size.width - 2.5) / 2,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _ThumbRingPainter old) => old.color != color;
}

/// عنصر شخص عنده حالات.
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.group,
    required this.style,
    this.avatarImage,
    required this.onTap,
    required this.onLongPress,
  });

  final StatusGroup group;
  final StatusRingStyle style;
  final ImageProvider? avatarImage;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final name = group.author.displayName.isEmpty
        ? 'مستخدم'
        : group.author.displayName;

    return SizedBox(
      width: 68,
      child: Column(
        children: <Widget>[
          SizedBox(
            width: 64,
            height: 64,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                GestureDetector(
                  onTap: onTap,
                  onLongPress: onLongPress,
                  child: StatusRing(
                    initial: group.author.initial,
                    seed: name,
                    avatarUrl: group.author.avatarUrl,
                    avatarImage: avatarImage,
                    style: style,
                    segmentCount: group.items.length,
                  ),
                ),
                if (style == StatusRingStyle.muted)
                  PositionedDirectional(
                    bottom: 0,
                    end: 0,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: t.surfaceSubtle,
                        shape: BoxShape.circle,
                        border: Border.all(color: t.surfaceBg, width: 1.5),
                      ),
                      child: Icon(
                        Icons.volume_off_rounded,
                        size: 10,
                        color: t.textSecondary,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: context.typography.caption.fontSize,
              height: 1.33,
              fontWeight:
                  style == StatusRingStyle.unseen ? FontWeight.w600 : FontWeight.w400,
              color: style == StatusRingStyle.unseen
                  ? t.textPrimary
                  : t.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StripSkeleton extends StatelessWidget {
  const _StripSkeleton({required this.tokens});

  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.only(top: 12, bottom: 10, left: 16, right: 16),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(width: 12),
      itemBuilder: (context, index) => Column(
        children: <Widget>[
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: tokens.surfaceSubtle,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(height: 6),
          Container(
            width: 44,
            height: 10,
            decoration: BoxDecoration(
              color: tokens.surfaceSubtle,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ],
      ),
    );
  }
}
