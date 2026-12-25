import 'dart:async';

import 'package:flutter/material.dart';

import '../../domain/models/app_user.dart';
import '../../data/status_repository.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import 'status_composer_screen.dart';
import '../../domain/models/status.dart';
import 'status_viewer_screen.dart';

/// تبويب «التحديثات»: صفحة كاملة للحالات — حالتي، الحالات الجديدة،
/// والشوهدت مؤخرًا. بدل الشريط الأفقي اللي كان فوق قائمة المحادثات.
class StatusPage extends StatefulWidget {
  const StatusPage({
    super.key,
    required this.repository,
    required this.me,
    this.refreshTick = 0,
    this.now,
  });

  final StatusRepository repository;
  final AppUser me;
  final int refreshTick;
  final DateTime Function()? now;

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> {
  StatusFeed _feed = const StatusFeed.empty();
  bool _loading = true;
  String? _error;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(covariant StatusPage old) {
    super.didUpdateWidget(old);
    if (old.refreshTick != widget.refreshTick) unawaited(_load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final feed = await widget.repository.loadFeed();
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$error';
      });
    }
  }

  ({
    StatusGroup? mine,
    List<StatusGroup> unread,
    List<StatusGroup> seen,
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
    for (final group in built.others) {
      if (group.hasUnseen) {
        unread.add(group);
      } else {
        seen.add(group);
      }
    }
    return (mine: built.mine, unread: unread, seen: seen);
  }

  Future<void> _openComposer() async {
    final published = await Navigator.of(context).push<bool>(
      appVerticalPageRoute<bool>(
        (_) => StatusComposerScreen(repository: widget.repository),
      ),
    );
    if (published == true) await _load(silent: true);
  }

  Future<void> _openViewer(List<StatusGroup> groups, int index) async {
    if (groups.isEmpty) return;
    await Navigator.of(context).push<void>(
      appScalePageRoute<void>(
        (_) => StatusViewerScreen(
          groups: groups,
          initialGroup: index,
          repository: widget.repository,
          meId: widget.me.id,
          now: widget.now,
        ),
        from: 0.92,
      ),
    );
    await _load(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: TextButton(
          onPressed: () => _load(),
          child: const Text('مش قادر أجيب الحالات — جرّب تاني'),
        ),
      );
    }
    final arranged = _arranged();
    final all = <StatusGroup>[...arranged.unread, ...arranged.seen];
    return RefreshIndicator(
      onRefresh: () => _load(silent: true),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: <Widget>[
          _MyStatusRow(
            me: widget.me,
            onTap: _openComposer,
            hasStatus: arranged.mine != null,
            onView: arranged.mine == null
                ? null
                : () => _openViewer(<StatusGroup>[arranged.mine!], 0),
          ),
          const Divider(height: 1),
          if (arranged.unread.isNotEmpty) ...<Widget>[
            const _SectionTitle('التحديثات'),
            for (int i = 0; i < arranged.unread.length; i++)
              _StatusRow(
                group: arranged.unread[i],
                onTap: () => _openViewer(all, i),
              ),
          ],
          if (arranged.seen.isNotEmpty) ...<Widget>[
            const _SectionTitle('شوهدت مؤخرًا'),
            for (int i = 0; i < arranged.seen.length; i++)
              _StatusRow(
                group: arranged.seen[i],
                onTap: () =>
                    _openViewer(all, arranged.unread.length + i),
                dimmed: true,
              ),
          ],
          if (arranged.unread.isEmpty && arranged.seen.isEmpty)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u32, Space.u16, Space.u16),
              child: Text(
                'مفيش حالات من حد لسه. لما حد ينشر حالة هتلاقيها هنا.',
                textAlign: TextAlign.center,
              ),
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u16, Space.u16, Space.u6),
      child: Text(
        text,
        style: context.texts.labelMedium
            ?.copyWith(color: context.colors.textSecondary),
      ),
    );
  }
}

/// «حالتي»: لو مفيش حالة بتبقى دعوة لإضافة واحدة.
class _MyStatusRow extends StatelessWidget {
  const _MyStatusRow({
    required this.me,
    required this.onTap,
    required this.hasStatus,
    this.onView,
  });

  final AppUser me;
  final VoidCallback onTap;
  final bool hasStatus;
  final VoidCallback? onView;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onView ?? onTap,
      leading: Stack(
        children: <Widget>[
          UserAvatar(name: me.displayName, uid: me.id, radius: 24),
          PositionedDirectional(
            bottom: -2,
            end: -2,
            child: Material(
              color: context.colors.primary,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(2),
                  child: Icon(Icons.add,
                      size: Sizes.iconXs, color: context.colors.onPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
      title: Text('حالتي'),
      subtitle: Text(hasStatus ? 'اضغط عشان تشوف حالتك' : 'إضافة حالة'),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.group,
    required this.onTap,
    this.dimmed = false,
  });

  final StatusGroup group;
  final VoidCallback onTap;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final name = group.author.displayName.isEmpty
        ? 'مستخدم'
        : group.author.displayName;
    return ListTile(
      onTap: onTap,
      leading: UserAvatar(name: name, uid: group.author.id, radius: 24),
      title: Text(
        name,
        style: TextStyle(
          color: dimmed ? context.colors.textSecondary : null,
          fontWeight: dimmed ? FontWeight.w400 : FontWeight.w600,
        ),
      ),
      subtitle: Text(dimmed ? 'شوهدت' : 'حالة جديدة'),
    );
  }
}
