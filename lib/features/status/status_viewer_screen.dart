import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';
import '../chat/cached_media_image.dart';
import 'status_viewers_sheet.dart';

/// عارض الحالات: شريط تقدم، انتقال تلقائي، تنقّل بالضغط، وإغلاق بالسحب لتحت.
///
/// الترتيب: المجموعة اللي اتفتحت الأول، وبعدها باقي المجموعات بالترتيب اللي
/// جاي من الشريط — يعني خلصت حالات شخص، بتنتقل لحالات اللي بعده، ولو مفيش
/// حد بعده الشاشة بتقفل.
class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.groups,
    required this.initialGroup,
    required this.repository,
    required this.meId,
    this.now,
    this.textDuration = const Duration(seconds: 5),
    this.imageDuration = const Duration(seconds: 7),
  });

  final List<StatusGroup> groups;
  final int initialGroup;
  final StatusRepository repository;
  final String meId;

  /// للاختبارات: ساعة ثابتة.
  final DateTime Function()? now;

  final Duration textDuration;
  final Duration imageDuration;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;
  late final List<StatusGroup> _groups;
  late int _groupIndex;
  int _itemIndex = 0;

  /// اللي اتسجلت مشاهدته في الجلسة دي — عشان ما نكررش نداء السيرفر
  /// لكل إعادة رسم (المفتاح في الداتابيز بيمنع التكرار أصلاً، ده توفير شبكة).
  final Set<String> _marked = <String>{};

  bool _paused = false;
  double _dragDy = 0;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _groups = <StatusGroup>[
      for (final group in widget.groups)
        if (group.items.isNotEmpty) group,
    ];
    _groupIndex = widget.initialGroup.clamp(0, _groups.length - 1);
    _progress = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _startCurrent();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  StatusGroup get _group => _groups[_groupIndex];
  StatusItem get _item => _group.items[_itemIndex];
  bool get _isMine => _group.author.id == widget.meId;

  Duration get _itemDuration =>
      _item.isImage ? widget.imageDuration : widget.textDuration;

  void _startCurrent() {
    if (_groups.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      return;
    }
    _markIfNeeded();
    _progress
      ..stop()
      ..duration = _itemDuration
      ..value = 0;
    if (!_paused) _progress.forward();
  }

  void _markIfNeeded() {
    if (_isMine) return;
    final item = _item;
    if (_group.seenIds.contains(item.id) || _marked.contains(item.id)) return;
    _marked.add(item.id);
    // تسجيل المشاهدة مرة واحدة: أول ما الحالة تظهر على الشاشة.
    unawaited(widget.repository.markViewed(item.id).catchError((_) {}));
  }

  void _next() {
    if (!mounted) return;
    if (_itemIndex + 1 < _group.items.length) {
      setState(() => _itemIndex++);
      _startCurrent();
      return;
    }
    if (_groupIndex + 1 < _groups.length) {
      setState(() {
        _groupIndex++;
        _itemIndex = 0;
      });
      _startCurrent();
      return;
    }
    _close();
  }

  void _previous() {
    if (!mounted) return;
    if (_itemIndex > 0) {
      setState(() => _itemIndex--);
      _startCurrent();
      return;
    }
    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _itemIndex = _groups[_groupIndex].items.length - 1;
      });
      _startCurrent();
      return;
    }
    // أول حالة في أول مجموعة: بنعيد من الأول.
    _startCurrent();
  }

  void _close() {
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  void _togglePause(bool pause) {
    if (_paused == pause) return;
    setState(() => _paused = pause);
    if (pause) {
      _progress.stop();
    } else {
      _progress.forward();
    }
  }

  Future<void> _openViewers() async {
    _togglePause(true);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: context.tokens.surface,
      builder: (_) => StatusViewersSheet(
        repository: widget.repository,
        statusId: _item.id,
        now: widget.now,
      ),
    );
    _togglePause(false);
  }

  Future<void> _deleteCurrent() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تحذف الحالة؟'),
        content: const Text('الحالة هتتشال من عندك ومن عند اللي شافوها.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('احذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.repository.deleteStatus(_item);
    } catch (_) {}
    if (!mounted) return;
    _next();
  }

  @override
  Widget build(BuildContext context) {
    if (_groups.isEmpty) {
      return const Scaffold(backgroundColor: Colors.black);
    }
    final media = MediaQuery.of(context);
    final item = _item;
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final width = media.size.width;
          final dx = details.localPosition.dx;
          // في العربي الشمال = التالي، وفي الإنجليزي اليمين = التالي.
          final next = isRtl ? dx < width / 2 : dx > width / 2;
          if (next) {
            _next();
          } else {
            _previous();
          }
        },
        onLongPressStart: (_) => _togglePause(true),
        onLongPressEnd: (_) => _togglePause(false),
        onVerticalDragUpdate: (details) {
          if (details.delta.dy > 0 || _dragDy > 0) {
            setState(() {
              _dragDy = (_dragDy + details.delta.dy).clamp(0.0, 400.0);
            });
          }
        },
        onVerticalDragEnd: (_) {
          if (_dragDy > 120) {
            _close();
          } else {
            setState(() => _dragDy = 0);
          }
        },
        child: Transform.translate(
          offset: Offset(0, _dragDy),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _StatusCanvas(item: item, key: ValueKey<String>(item.id)),
              // تعتيم متدرج فوق وتحت عشان النص يبان على أي صورة.
              const _Scrims(),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    child: Column(
                      children: <Widget>[
                        _ProgressBars(
                          count: _group.items.length,
                          index: _itemIndex,
                          progress: _progress,
                        ),
                        const SizedBox(height: 10),
                        _Header(
                          group: _group,
                          item: item,
                          now: _now,
                          isMine: _isMine,
                          onClose: _close,
                          onViewers: _isMine ? _openViewers : null,
                          onDelete: _isMine ? _deleteCurrent : null,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// جسم الحالة: لون + نص، أو صورة مع تعليق.
class _StatusCanvas extends StatelessWidget {
  const _StatusCanvas({super.key, required this.item});

  final StatusItem item;

  @override
  Widget build(BuildContext context) {
    if (item.isImage && (item.mediaPath ?? '').isNotEmpty) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          CachedMediaImage(
            path: item.mediaPath!,
            fit: BoxFit.contain,
            errorWidget: const Center(
              child: Icon(Icons.broken_image_outlined, color: Colors.white54),
            ),
          ),
          if (item.displayText.isNotEmpty)
            Positioned(
              left: 20,
              right: 20,
              bottom: 40,
              child: Text(
                item.displayText,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: AppTheme.fontFamily,
                  fontSize: 18,
                  height: 1.45,
                  color: Colors.white,
                  shadows: <Shadow>[
                    Shadow(blurRadius: 8, color: Colors.black54),
                  ],
                ),
              ),
            ),
        ],
      );
    }

    final color = Color(item.backgroundColor ?? 0xFF1D272C);
    final onColor = color.computeLuminance() > 0.5
        ? const Color(0xFF111618)
        : Colors.white;
    return ColoredBox(
      color: color,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Text(
            item.displayText,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTheme.fontFamily,
              fontSize: 26,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: onColor,
              letterSpacing: 0,
            ),
          ),
        ),
      ),
    );
  }
}

class _Scrims extends StatelessWidget {
  const _Scrims();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: Column(
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Color(0x99000000), Color(0x00000000)],
              ),
            ),
            child: SizedBox(height: 140, width: double.infinity),
          ),
          Spacer(),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: <Color>[Color(0x88000000), Color(0x00000000)],
              ),
            ),
            child: SizedBox(height: 120, width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// شريط التقدم: مقطع لكل حالة في المجموعة.
class _ProgressBars extends StatelessWidget {
  const _ProgressBars({
    required this.count,
    required this.index,
    required this.progress,
  });

  final int count;
  final int index;
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: <Widget>[
        for (var i = 0; i < count; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(end: i == count - 1 ? 0 : 4),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(2),
                child: SizedBox(
                  height: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      const ColoredBox(color: Color(0x59FFFFFF)),
                      if (i < index)
                        const ColoredBox(color: Colors.white)
                      else if (i == index)
                        AnimatedBuilder(
                          animation: progress,
                          builder: (context, _) => FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: progress.value.clamp(0.0, 1.0),
                            child: const ColoredBox(color: Colors.white),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.group,
    required this.item,
    required this.now,
    required this.isMine,
    required this.onClose,
    required this.onViewers,
    required this.onDelete,
  });

  final StatusGroup group;
  final StatusItem item;
  final DateTime now;
  final bool isMine;
  final VoidCallback onClose;
  final VoidCallback? onViewers;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    const text = TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: Colors.white,
      fontSize: 15,
      fontWeight: FontWeight.w600,
      height: 1.4,
    );
    const meta = TextStyle(
      fontFamily: AppTheme.fontFamily,
      color: Colors.white70,
      fontSize: 12,
      height: 1.4,
    );

    return Row(
      children: <Widget>[
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            color: Color(0x33FFFFFF),
            shape: BoxShape.circle,
          ),
          alignment: Alignment.center,
          child: Text(
            group.author.initial,
            style: text.copyWith(fontSize: 16),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                isMine ? 'حالتي' : group.author.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text,
              ),
              Text(
                statusAgeLabel(item.createdAt, now),
                style: meta,
              ),
            ],
          ),
        ),
        if (isMine && onViewers != null)
          IconButton(
            tooltip: 'المشاهدون',
            onPressed: onViewers,
            icon: const Icon(Icons.visibility_outlined, color: Colors.white),
          ),
        if (isMine && onDelete != null)
          IconButton(
            tooltip: 'حذف الحالة',
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline, color: Colors.white),
          ),
        IconButton(
          tooltip: 'إغلاق',
          onPressed: onClose,
          icon: const Icon(Icons.close, color: Colors.white),
        ),
      ],
    );
  }
}

/// زر الرجوع في أندرويد بيقفل العارض (مش بيرجع لشاشة تانية).
class StatusViewerRoute extends PageRouteBuilder<void> {
  StatusViewerRoute({required this.builder})
      : super(
          opaque: false,
          pageBuilder: (context, animation, secondaryAnimation) =>
              builder(context),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        );

  final WidgetBuilder builder;
}

/// تنبيه لمسي خفيف عند الانتقال — بيستخدمه العارض لما يفتح (اختياري).
Future<void> statusHapticTap() async {
  try {
    await HapticFeedback.selectionClick();
  } catch (_) {}
}
