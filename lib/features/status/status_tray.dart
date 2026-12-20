import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/models/app_user.dart';
import '../../data/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';
import 'status_composer_screen.dart';
import 'status_ring.dart';
import 'status_viewer_screen.dart';

/// شريط الحالات اللي فوق قائمة المحادثات: حالتي + حالات اللي عندي.
///
/// الشريط بيدير تحميله بنفسه (ومش بيمنع قائمة المحادثات من الظهور لو
/// فشل التحميل)، وبيتنضّف بعد أي نشر أو مشاهدة. [refreshTick] بيتغيّر من
/// الشاشة الأم لما المستخدم يسحب للتحديث.
class StatusTray extends StatefulWidget {
  const StatusTray({
    super.key,
    required this.repository,
    required this.me,
    this.refreshTick = 0,
    this.now,
  });

  final StatusRepository repository;
  final AppUser me;
  final int refreshTick;

  /// للاختبارات: ساعة ثابتة بدل الوقت الحقيقي.
  final DateTime Function()? now;

  @override
  State<StatusTray> createState() => StatusTrayState();
}

class StatusTrayState extends State<StatusTray> {
  StatusFeed _feed = const StatusFeed.empty();
  bool _loading = true;
  String? _error;
  Timer? _cleanupTimer;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // تنظيف المنتهي: مرة عند فتح الشاشة، ومرة كل ساعة لو الشاشة فضلت مفتوحة.
    // الدالة على السيرفر idempotent (بتمسح اللي انتهى بس).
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
    } catch (_) {
      // التنظيف مش حرج: لو فشل، الشريط لسه بيفلتر المنتهي بنفسه.
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final feed = await widget.repository.loadFeed();
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'تعذّر تحميل الحالات';
      });
    }
  }

  /// إعادة القراءة من بره (بعد النشر أو المشاهدة).
  Future<void> reload() => _load(silent: true);

  List<StatusGroup> _orderedGroups() {
    final built = buildStatusGroups(
      items: _feed.items,
      authors: _feed.authors,
      mySeenIds: _feed.mySeenIds,
      meId: widget.me.id,
      now: _now,
    );
    return <StatusGroup>[
      if (built.mine != null) built.mine!,
      ...built.others,
    ];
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
    // المشاهدة بتتسجل في العارض، فبنعيد قراءة اللي اتشاف عشان الحلقة تتقفل.
    await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final groups = _orderedGroups();
    final mine = groups.isNotEmpty && groups.first.author.id == widget.me.id
        ? groups.first
        : null;
    final others = mine == null ? groups : groups.sublist(1);

    if (_error != null && _feed.isEmpty) {
      return SizedBox(
        height: 116,
        child: Center(
          child: TextButton.icon(
            onPressed: () => unawaited(_load()),
            icon: const Icon(Icons.refresh, size: 18),
            label: Text(_error!, style: context.texts.labelMedium),
          ),
        ),
      );
    }

    return SizedBox(
      height: 116,
      child: _loading && _feed.isEmpty
          ? const _TraySkeleton()
          : ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsets.symmetric(
                horizontal: t.spacing.md,
                vertical: t.spacing.sm,
              ),
              itemCount: 1 + others.length,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return _MineTile(
                    initial: widget.me.initial,
                    seed: widget.me.displayName.isEmpty
                        ? widget.me.username
                        : widget.me.displayName,
                    avatarUrl: widget.me.avatarUrl,
                    hasStatus: mine != null,
                    label: mine == null ? 'حالتي' : 'حالتي',
                    onTap: () {
                      if (mine == null) {
                        unawaited(_openComposer());
                      } else {
                        unawaited(_openViewer(groups, 0));
                      }
                    },
                    onAdd: () => unawaited(_openComposer()),
                  );
                }
                final group = others[index - 1];
                return _StatusTile(
                  group: group,
                  now: _now,
                  onTap: () => unawaited(_openViewer(groups, index)),
                );
              },
            ),
    );
  }
}

class _MineTile extends StatelessWidget {
  const _MineTile({
    required this.initial,
    required this.seed,
    required this.avatarUrl,
    required this.hasStatus,
    required this.label,
    required this.onTap,
    required this.onAdd,
  });

  final String initial;
  final String seed;
  final String? avatarUrl;
  final bool hasStatus;
  final String label;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final texts = context.texts;
    final scheme = context.colors;

    return SizedBox(
      width: 80,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radii.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                StatusRing(
                  initial: initial,
                  seed: seed,
                  avatarUrl: avatarUrl,
                  hasUnseen: hasStatus,
                ),
                PositionedDirectional(
                  end: -2,
                  bottom: -2,
                  child: Semantics(
                    button: true,
                    label: 'أضف حالة',
                    child: InkResponse(
                      onTap: onAdd,
                      radius: 18,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          shape: BoxShape.circle,
                          border: Border.all(color: t.bg, width: 2),
                        ),
                        child: Icon(
                          Icons.add,
                          size: 14,
                          color: scheme.onPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            SizedBox(height: t.spacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: texts.labelSmall?.copyWith(color: t.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({
    required this.group,
    required this.now,
    required this.onTap,
  });

  final StatusGroup group;
  final DateTime now;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final texts = context.texts;

    return SizedBox(
      width: 80,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(t.radii.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            StatusRing(
              initial: group.author.initial,
              seed: group.author.displayName.isEmpty
                  ? group.author.id
                  : group.author.displayName,
              avatarUrl: group.author.avatarUrl,
              hasUnseen: group.hasUnseen,
            ),
            SizedBox(height: t.spacing.xs),
            Text(
              group.author.displayName.isEmpty
                  ? 'مستخدم'
                  : group.author.displayName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: texts.labelSmall?.copyWith(
                color: group.hasUnseen ? t.textPrimary : t.textSecondary,
                fontWeight:
                    group.hasUnseen ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TraySkeleton extends StatelessWidget {
  const _TraySkeleton();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.symmetric(
        horizontal: t.spacing.md,
        vertical: t.spacing.sm,
      ),
      itemCount: 4,
      itemBuilder: (context, index) => Padding(
        padding: EdgeInsetsDirectional.only(end: t.spacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: t.skeletonBase,
                shape: BoxShape.circle,
              ),
            ),
            SizedBox(height: t.spacing.xs),
            Container(
              width: 44,
              height: 10,
              decoration: BoxDecoration(
                color: t.skeletonBase,
                borderRadius: BorderRadius.circular(t.radii.xs),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
