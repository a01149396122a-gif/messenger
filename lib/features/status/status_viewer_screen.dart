import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/models/status.dart';
import '../../data/status_media.dart';
import '../../data/status_repository.dart';
import 'status_delete_dialog.dart';
import 'status_image.dart';
import 'status_report_sheet.dart';
import 'status_ring.dart';
import '../../theme/status_tokens.dart';
import 'status_viewers_sheet.dart';
import '../../theme/design_tokens.dart';
import '../../design/app_icons.dart';

/// عارض الحالات.
///
/// الطبقات: الخلفية (تدرّج إشعاعي للنص / صورة) ← تعتيم علوي وسفلي ← شريط
/// التقدم ← الهيدر ← مناطق اللمس (يمين 30% سابق، يسار 30% تالي، النص 40%
/// إيقاف مؤقت) ← الشريط السفلي (كبسولة مشاهدات للمالك / حقل رد للزائر).
class StatusViewerScreen extends StatefulWidget {
  const StatusViewerScreen({
    super.key,
    required this.groups,
    required this.initialGroup,
    required this.repository,
    required this.meId,
    this.now,
    this.textDuration = statusDur5s,
    this.imageDuration = statusDur7s,
    this.onSaved,
    this.avatarImages,
  });

  final List<StatusGroup> groups;
  final int initialGroup;
  final StatusRepository repository;
  final String meId;
  final DateTime Function()? now;
  final Duration textDuration;
  final Duration imageDuration;

  /// بيتنادى بعد «حفظ على الجهاز» بنجاح (SnackBar عند الشاشة الأم).
  final ValueChanged<String>? onSaved;

  /// للقطات والاختبارات: صور أفاتار جاهزة بالـid.
  final Map<String, ImageProvider>? avatarImages;

  @override
  State<StatusViewerScreen> createState() => _StatusViewerScreenState();
}

class _StatusViewerScreenState extends State<StatusViewerScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _progress;
  late final List<StatusGroup> _groups;
  late int _groupIndex;
  int _itemIndex = 0;
  final StatusMedia _media = StatusMedia();

  final Set<String> _marked = <String>{};
  bool _paused = false;
  double _dragY = 0;
  bool _chromeVisible = true;

  final TextEditingController _reply = TextEditingController();
  final FocusNode _replyFocus = FocusNode();
  bool _sendingReply = false;
  bool _replyExpanded = false;
  bool _authorMuted = false;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _groups = <StatusGroup>[
      for (final group in widget.groups)
        if (group.items.isNotEmpty) group,
    ];
    _groupIndex =
        _groups.isEmpty ? 0 : widget.initialGroup.clamp(0, _groups.length - 1);
    _progress = AnimationController(vsync: this)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed) _next();
      });
    _loadMuteState();
    _warmNeighbours();
    // كل فتح بيبدأ بحقل فاضي، حتى لو فيه بقايا من مرة سابقة.
    _reply.clear();
    _replyFocus.addListener(() {
      if (mounted) setState(() => _paused = _replyFocus.hasFocus || _paused);
      if (_replyFocus.hasFocus) _progress.stop();
    });
    _startCurrent();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    _replyFocus.unfocus();
    _reply.clear();
    SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    _reply.dispose();
    _replyFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _progress.stop();
    } else if (state == AppLifecycleState.resumed && !_paused) {
      _progress.forward();
    }
  }

  Future<void> _loadMuteState() async {
    if (_groups.isEmpty) return;
    final muted = await widget.repository.isAuthorMuted(_group.author.id);
    if (mounted) setState(() => _authorMuted = muted);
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
    unawaited(widget.repository.markViewed(item.id).catchError((_) {}));
  }

  /// بيسخّن لينك قراءة الحالات التانية في نفس المجموعة (وأول حالة في اللي
  /// بعدها) قبل ما المستخدم يوصلها. من غير ده كل حالة بتفتح على شاشة سودة
  /// وسبينر لحد ما `media-read-url` يرجع.
  void _warmNeighbours() {
    if (_groups.isEmpty) return;
    final items = _groups[_groupIndex].items;
    for (var i = 0; i < items.length; i++) {
      if (i == _itemIndex) continue;
      final path = items[i].mediaPath;
      if (path != null && path.isNotEmpty) {
        unawaited(_media.warmUrl(path));
      }
    }
    if (_groupIndex + 1 < _groups.length) {
      final next = _groups[_groupIndex + 1].items.first.mediaPath;
      if (next != null && next.isNotEmpty) unawaited(_media.warmUrl(next));
    }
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
    _startCurrent();
  }

  void _nextPerson() {
    if (_groupIndex + 1 < _groups.length) {
      setState(() {
        _groupIndex++;
        _itemIndex = 0;
      });
      _startCurrent();
    }
  }

  void _previousPerson() {
    if (_groupIndex > 0) {
      setState(() {
        _groupIndex--;
        _itemIndex = 0;
      });
      _startCurrent();
    }
  }

  void _close() {
    if (!mounted) return;
    // الكيبورد وحقل الرد لازم يتقفلوا قبل الخروج، وإلا الفوكس يفضل شايل
    // شجرة الواجهة بعد ما الشاشة تقفل.
    _replyFocus.unfocus();
    _reply.clear();
    FocusScope.of(context).unfocus();
    // على الويب عنصر الإدخال المخفي بيفضل في الـDOM بقيمة الرد وبيتقرا
    // كـtextbox بعد قفل العارض، فلازم نفصل العميل عن المحرك صراحةً.
    SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
    SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    Navigator.of(context).maybePop();
  }

  void _setPaused(bool pause) {
    if (_paused == pause) return;
    setState(() => _paused = pause);
    if (pause) {
      _progress.stop();
    } else {
      _progress.forward();
    }
  }

  Future<void> _openViewers() async {
    _setPaused(true);
    await showStatusViewersSheet(
      context,
      repository: widget.repository,
      statusId: _item.id,
      now: widget.now,
    );
    _setPaused(false);
  }

  Future<void> _delete() async {
    _setPaused(true);
    final confirmed = await showStatusDeleteDialog(context);
    if (!mounted) return;
    _setPaused(false);
    if (confirmed != true) return;
    try {
      await widget.repository.deleteStatus(_item);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: statusDur3s,
          content: Text('الحذف مافيش، جرّب تاني'),
        ),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        duration: statusDur2500ms,
        content: Text('تم حذف الحالة'),
      ),
    );
    _next();
  }

  Future<void> _save() async {
    final message = await widget.repository.saveStatus(_item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: statusDur3s,
        content: Text(message),
      ),
    );
    widget.onSaved?.call(message);
  }

  Future<void> _toggleMute() async {
    final muted = await widget.repository.isAuthorMuted(_group.author.id);
    await widget.repository.setAuthorMuted(_group.author.id, !muted);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: statusDur4s,
        content: Text(
          muted
              ? 'تم إلغاء كتم حالات ${_group.author.displayName}'
              : 'تم كتم حالات ${_group.author.displayName}',
        ),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () => unawaited(
            widget.repository.setAuthorMuted(_group.author.id, muted),
          ),
        ),
      ),
    );
    if (mounted) setState(() => _authorMuted = !muted);
    if (!muted) _nextPerson();
  }

  Future<void> _report() async {
    _setPaused(true);
    final sent = await showStatusReportSheet(
      context,
      onReport: (reason, alsoMute) async {
        await widget.repository.reportStatus(
          item: _item,
          reason: reason,
        );
        if (alsoMute) {
          await widget.repository.setAuthorMuted(_group.author.id, true);
        }
      },
    );
    if (!mounted) return;
    _setPaused(false);
    if (sent == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تم استلام بلاغك وسنراجعه')),
      );
      _next();
    }
  }

  Future<void> _sendReply([String? quick]) async {
    final text = (quick ?? _reply.text).trim();
    if (text.isEmpty || _sendingReply) return;
    setState(() => _sendingReply = true);
    try {
      await widget.repository.replyToStatus(item: _item, text: text);
      if (!mounted) return;
      _reply.clear();
      _replyFocus.unfocus();
      // المحرك بيسيب عنصر الإدخال في الصفحة بقيمته القديمة، فالرد الجاي
      // بيتلزق على القديم والنص يبان في شاشة تانية. لازم نفصل العميل.
      SystemChannels.textInput.invokeMethod<void>('TextInput.clearClient');
      SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      setState(() {
        _sendingReply = false;
        _replyExpanded = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          duration: statusDur2s,
          content: Text('تم إرسال ردك'),
        ),
      );
      _setPaused(false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _sendingReply = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الرد مابعتش، جرّب تاني')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_groups.isEmpty) {
      return const Scaffold(backgroundColor: statusMatBlack);
    }
    final t = statusTokensOf(context);
    final media = MediaQuery.of(context);
    final item = _item;
    // شاشة مش في المقدمة = مفيش داعي تقرا منها أي حاجة. من غير ده حقل الرد
    // بيفضل في شجرة الوصول ويقراه قارئ الشاشة وهو مش ظاهر.
    final route = ModalRoute.of(context);

    return ExcludeSemantics(
      excluding: route != null && !route.isCurrent,
      child: _buildViewer(context, t, media, item),
    );
  }

  Widget _buildViewer(
    BuildContext context,
    StatusTokens t,
    MediaQueryData media,
    StatusItem item,
  ) {
    return Scaffold(
      backgroundColor: t.viewerCanvas,
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (details) {
          final width = media.size.width;
          final dx = details.localPosition.dx;
          // RTL صريح: يمين الشاشة = السابق، شمالها = التالي.
          if (dx > width * 0.70) {
            _previous();
          } else if (dx < width * 0.30) {
            _next();
          }
        },
        onLongPressStart: (_) {
          _setPaused(true);
          setState(() => _chromeVisible = false);
        },
        onLongPressEnd: (_) {
          setState(() => _chromeVisible = true);
          _setPaused(false);
        },
        onVerticalDragUpdate: (details) {
          setState(() {
            _dragY = (_dragY + details.delta.dy).clamp(-400.0, 400.0);
          });
        },
        onVerticalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (_dragY > 96 || velocity > 500) {
            _close();
          } else if (_dragY < -48 || velocity < -300) {
            if (_isMine) {
              unawaited(_openViewers());
            } else {
              _replyFocus.requestFocus();
            }
            setState(() => _dragY = 0);
          } else {
            setState(() => _dragY = 0);
          }
        },
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -250) {
            _nextPerson();
          } else if (velocity > 250) {
            _previousPerson();
          }
        },
        child: Transform.translate(
          offset: Offset(0, _dragY),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _StatusCanvas(item: item, key: ValueKey<String>(item.id)),
              const _Scrims(),
              Positioned.fill(
                child: SafeArea(
                  child: Column(
                    children: <Widget>[
                      AnimatedOpacity(
                        opacity: _chromeVisible ? 1 : 0,
                        duration: statusDur150ms,
                        child: Column(
                          children: <Widget>[
                            const SizedBox(height: Space.u8),
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: Space.u12),
                              child: _ProgressBars(
                                count: _group.items.length,
                                index: _itemIndex,
                                progress: _progress,
                              ),
                            ),
                            const SizedBox(height: Space.u8),
                            _Header(
                              avatarImage:
                                  widget.avatarImages?[_group.author.id],
                              group: _group,
                              item: item,
                              now: _now,
                              isMine: _isMine,
                              onClose: _close,
                              onDelete: _isMine ? _delete : null,
                              onSave: _isMine ? _save : null,
                              onNewStatus: _isMine ? () => _close() : null,
                              onMute: _isMine ? null : _toggleMute,
                              onReport: _isMine ? null : _report,
                              muted: _authorMuted,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (_isMine)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, Space.u10),
                          child: _ViewersCapsule(
                            repository: widget.repository,
                            statusId: item.id,
                            onTap: _openViewers,
                          ),
                        )
                      else
                        _ReplyBar(
                          controller: _reply,
                          focusNode: _replyFocus,
                          authorName: _group.author.displayName,
                          sending: _sendingReply,
                          expanded: _replyExpanded,
                          onExpand: () => setState(() => _replyExpanded = true),
                          onSend: _sendReply,
                          tokens: t,
                        ),
                    ],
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

/// جسم الحالة: صورة على خلفية سينمائية، أو نص على تدرّج لوني.
class _StatusCanvas extends StatelessWidget {
  const _StatusCanvas({super.key, required this.item});

  final StatusItem item;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);

    if (item.isVideo && (item.mediaPath ?? '').isNotEmpty) {
      return ColoredBox(
        color: t.viewerCanvas,
        child: StatusVideo(path: item.mediaPath!),
      );
    }

    if (item.isImage && (item.mediaPath ?? '').isNotEmpty) {
      return ColoredBox(
        color: t.viewerCanvas,
        // من غير errorWidget مخصص: StatusImage بتعرض رسالة واضحة + إعادة
        // محاولة بدل الشاشة السوداء لو الصورة ما فتحتش.
        child: StatusImage(path: item.mediaPath!, fit: BoxFit.contain),
      );
    }

    // حالة ميديا من غير مسار (صف تالف أو لسه بيترفع): قبل كده كانت بتقع في
    // فرع النص فتطلع شاشة بتدرّج لون من غير أي محتوى — ودايرة لون في الشريط
    // من غير نص. بنعرض رسالة واضحة بدلها.
    if (!item.isText) {
      return ColoredBox(
        color: t.viewerCanvas,
        child: const StatusMediaError(),
      );
    }

    final color = Color(item.backgroundColor ?? statusBackgroundColors.first);
    final style = statusTextStyleFor(item.displayText.length);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: statusBackgroundGradient(color)),
      child: Center(
        child: ConstrainedBox(
          // سقف عرض صريح للنص: لو أي أب إدّى عرض غير محدود (Row أو سكرول
          // أفقي)، النص كان بيتقاس بطوله الكامل فيوسّع مساحة سكرول الصفحة
          // على الويب ويزح الـglass pane.
          constraints: BoxConstraints(maxWidth: statusWrapCap(context)),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.u28, vertical: Space.u24),
            child: Text(
              item.displayText,
              textAlign: TextAlign.center,
              softWrap: true,
              overflow: TextOverflow.clip,
              textDirection: TextDirection.rtl,
              // مقياس التطبيق (AppTextScale) هو المرجع: النص بيتكبر مع إعداد
              // حجم الخط زي المحادثات بالظبط.
              textScaler: MediaQuery.textScalerOf(context),
              style: style.copyWith(
                color: statusMatWhite,
                shadows: const <Shadow>[
                  Shadow(
                    color: statusInk33000000,
                    blurRadius: Sizes.textShadowBlur,
                    offset: Sizes.textShadowOffset,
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
                colors: <Color>[statusInkA6000000, statusInk00000000],
              ),
            ),
            child: SizedBox(height: Space.u120, width: double.infinity),
          ),
          Spacer(),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: <Color>[statusInkB3000000, statusInk00000000],
              ),
            ),
            child: SizedBox(height: Space.u140, width: double.infinity),
          ),
        ],
      ),
    );
  }
}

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
              padding: EdgeInsetsDirectional.only(
                end: i == count - 1 ? 0 : Space.u4,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.r1_5),
                child: SizedBox(
                  height: 3,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      const ColoredBox(color: statusInk6BFFFFFF),
                      if (i < index)
                        const ColoredBox(color: statusMatWhite)
                      else if (i == index)
                        AnimatedBuilder(
                          animation: progress,
                          builder: (context, _) => FractionallySizedBox(
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: progress.value.clamp(0.0, 1.0),
                            child: const ColoredBox(color: statusMatWhite),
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
    this.avatarImage,
    required this.item,
    required this.now,
    required this.isMine,
    required this.onClose,
    required this.onDelete,
    required this.onSave,
    required this.onNewStatus,
    required this.onMute,
    required this.onReport,
    required this.muted,
  });

  final StatusGroup group;
  final ImageProvider? avatarImage;
  final StatusItem item;
  final DateTime now;
  final bool isMine;
  final VoidCallback onClose;
  final VoidCallback? onDelete;
  final VoidCallback? onSave;
  final VoidCallback? onNewStatus;
  final VoidCallback? onMute;
  final VoidCallback? onReport;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    const name = TextStyle(
      color: statusMatWhite,
      fontSize: statusFont15,
      fontWeight: FontWeight.w600,
      height: 1.3,
    );
    const time = TextStyle(
      color: statusInkFFE5ECE8,
      fontSize: statusFont12,
      fontWeight: FontWeight.w400,
      height: 1.3,
    );

    return SizedBox(
      // ارتفاع الهيدر بيكبر مع تكبير الخط، وإلا الاسم والوقت بيتقطعوا.
      height: MediaQuery.textScalerOf(context).scale(56).clamp(56.0, 140.0),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u12),
        child: Row(
          children: <Widget>[
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: statusInk66FFFFFF),
              ),
              child: ClipOval(
                child: StatusRing(
                  initial: group.author.initial,
                  seed: group.author.displayName.isEmpty
                      ? group.author.id
                      : group.author.displayName,
                  avatarUrl: group.author.avatarUrl,
                  avatarImage: avatarImage,
                  style: StatusRingStyle.seen,
                  size: 38,
                ),
              ),
            ),
            const SizedBox(width: Space.u10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Text(
                    isMine ? 'حالتي' : group.author.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: statusTextDirection(
                      isMine ? 'حالتي' : group.author.displayName,
                    ),
                    style: name,
                  ),
                  Text(
                    statusClockLabel(item.createdAt),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: time,
                  ),
                ],
              ),
            ),
            if (isMine && onDelete != null) ...<Widget>[
              IconButton(
                tooltip: 'حذف الحالة',
                onPressed: onDelete,
                icon: const Icon(
                  AppIcons.deleteOutlineRounded,
                  color: statusInkFFFFB3B3,
                ),
              ),
              const SizedBox(width: Space.u8),
              _MoreButton(
                isMine: true,
                onSave: onSave,
                onNewStatus: onNewStatus,
              ),
            ] else
              _MoreButton(isMine: false, onMute: onMute, onReport: onReport),
            IconButton(
              tooltip: 'إغلاق',
              onPressed: onClose,
              icon: const Icon(AppIcons.closeRounded, color: statusMatWhite),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoreButton extends StatelessWidget {
  const _MoreButton({
    required this.isMine,
    this.onSave,
    this.onNewStatus,
    this.onMute,
    this.onReport,
  });

  final bool isMine;
  final VoidCallback? onSave;
  final VoidCallback? onNewStatus;
  final VoidCallback? onMute;
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return PopupMenuButton<String>(
      tooltip: 'المزيد',
      icon: const Icon(AppIcons.moreVertRounded, color: statusMatWhite),
      onSelected: (value) {
        switch (value) {
          case 'save':
            onSave?.call();
            break;
          case 'new':
            onNewStatus?.call();
            break;
          case 'mute':
            onMute?.call();
            break;
          case 'report':
            onReport?.call();
            break;
        }
      },
      itemBuilder: (context) => <PopupMenuEntry<String>>[
        if (isMine) ...<PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'save',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.downloadRounded),
              title: const Text('حفظ على الجهاز'),
            ),
          ),
          PopupMenuItem<String>(
            value: 'new',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.addCircleOutline),
              title: const Text('إضافة حالة جديدة'),
            ),
          ),
        ] else ...<PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'mute',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(AppIcons.volumeOffRounded),
              title: const Text('كتم حالات صاحب الحالة'),
            ),
          ),
          PopupMenuItem<String>(
            value: 'report',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(AppIcons.flagOutlined, color: t.dangerAccent),
              title: Text(
                'إبلاغ عن الحالة',
                style: TextStyle(color: t.dangerAccent),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// كبسولة المشاهدات لصاحب الحالة.
class _ViewersCapsule extends StatefulWidget {
  const _ViewersCapsule({
    required this.repository,
    required this.statusId,
    required this.onTap,
  });

  final StatusRepository repository;
  final String statusId;
  final VoidCallback onTap;

  @override
  State<_ViewersCapsule> createState() => _ViewersCapsuleState();
}

class _ViewersCapsuleState extends State<_ViewersCapsule> {
  int? _count;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final count = await widget.repository.viewerCount(widget.statusId);
    if (mounted) setState(() => _count = count);
  }

  @override
  Widget build(BuildContext context) {
    final count = _count;
    final label = statusViewersLabel(count);
    return Center(
      child: GestureDetector(
        onTap: widget.onTap,
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 140),
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          decoration: BoxDecoration(
            color: statusInk29FFFFFF,
            borderRadius: BorderRadius.circular(Radii.r22),
            border: Border.all(color: statusInk4DFFFFFF),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                AppIcons.keyboardArrowUpRounded,
                size: 18,
                color: statusMatWhite,
              ),
              const Icon(
                AppIcons.visibilityOutlined,
                size: 18,
                color: statusMatWhite,
              ),
              const SizedBox(width: Space.u6),
              Text(
                label,
                style: const TextStyle(
                  color: statusMatWhite,
                  fontSize: statusFont14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شريط الرد على حالة شخص.
class _ReplyBar extends StatelessWidget {
  const _ReplyBar({
    required this.controller,
    required this.focusNode,
    required this.authorName,
    required this.sending,
    required this.expanded,
    required this.onExpand,
    required this.onSend,
    required this.tokens,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String authorName;
  final bool sending;
  final bool expanded;
  final VoidCallback onExpand;
  final Future<void> Function([String? quick]) onSend;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    final t = tokens;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fill = isDark ? statusInkFF1D2823 : statusMatWhite;
    final textColor = isDark ? statusInkFFF0F5F2 : statusInkFF121815;
    final hintColor = isDark ? statusInkFFA8B5AE : statusInkFF525D57;

    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, Space.u10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (focusNode.hasFocus)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.u8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  for (final emoji in <String>[
                    '❤️',
                    '😂',
                    '😮',
                    '😢',
                    '🔥',
                    '👍'
                  ])
                    GestureDetector(
                      onTap: () => onSend(emoji),
                      child: SizedBox(
                        width: 48,
                        height: 44,
                        child: Center(
                          child: Text(
                            emoji,
                            style: const TextStyle(fontSize: statusFont24),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Container(
                  // السقف نسبة من ارتفاع الشاشة مش رقم مثبت: مع تكبير الخط
                  // الحقل بيكبر، ولو زاد عن السقف بيسكرول من جوه.
                  constraints: BoxConstraints(
                    minHeight: 44,
                    maxHeight: (MediaQuery.sizeOf(context).height * 0.4)
                        .clamp(44.0, 320.0),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: Space.u14, vertical: Space.u10),
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(Radii.r22),
                    border:
                        isDark ? Border.all(color: statusInkFF6E7D76) : null,
                  ),
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    onTap: onExpand,
                    minLines: 1,
                    maxLines: 3,
                    style: TextStyle(fontSize: statusFont14, color: textColor),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    // النص الإرشادي على سطر واحد بـellipsis: مع تكبير الخط
                    // 2.0 على شاشة 320 كان بيلف سطرين ويقصّر الحقل.
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: 'رد على حالة $authorName...',
                      hintMaxLines: 1,
                      hintStyle:
                          TextStyle(fontSize: statusFont14, color: hintColor),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
              Semantics(
                button: true,
                label: 'إرسال',
                child: GestureDetector(
                  onTap: sending ? null : () => onSend(),
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: t.brandPrimary,
                      shape: BoxShape.circle,
                    ),
                    child: sending
                        ? Padding(
                            padding: const EdgeInsets.all(Space.u12),
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: t.onBrandPrimary,
                            ),
                          )
                        : Icon(
                            AppIcons.sendRounded,
                            size: 20,
                            color: t.onBrandPrimary,
                            textDirection: TextDirection.rtl,
                          ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
