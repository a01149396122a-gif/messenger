import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../design/app_motion.dart';

import '../../data/models/app_user.dart';
import '../../data/status_privacy_signal.dart';
import '../../data/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';
import 'status_composer_screen.dart';
import 'status_image.dart';
import 'status_ring.dart';
import '../../theme/status_tokens.dart';
import 'status_viewer_screen.dart';
import '../common/user_avatar.dart';
import '../../theme/design_tokens.dart';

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
    this.avatarImages,
    this.header,
    this.showTitle = false,
    this.title = 'شريط الحالات',
  });

  final StatusRepository repository;
  final AppUser me;
  final int refreshTick;
  final DateTime Function()? now;

  /// للقطات والاختبارات: صور أفاتار جاهزة بالـid، بدل تحميلها من الشبكة.
  final Map<String, ImageProvider>? avatarImages;

  /// عنوان جاهز فوق الشريط (قايمة المحادثات بتحطه). لو موجود بيغلب
  /// [showTitle]/[title].
  final Widget? header;

  /// عنوان «شريط الحالات» بالبنية الموحّدة (15 w700 textSecondary، حشوة
  /// start/end 16 وtop 12 وbottom 6) بدل ما كل شاشة ترسمه بطريقتها.
  final bool showTitle;
  final String title;

  @override
  State<StatusTray> createState() => StatusTrayState();
}

class StatusTrayState extends State<StatusTray> {
  StatusFeed _feed = const StatusFeed.empty();
  Set<String> _muted = <String>{};
  bool _loading = true;
  String? _error;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  RealtimeChannel? _channel;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    // التنظيف مسؤولية السيرفر (pg_cron كل ساعة) — العميل بيعرض الشغال بس
    // وبيفلتر المنتهي بنفسه لو السيرفر اتأخر لحظة.
    unawaited(_load());
    _subscribeRealtime();
  }

  /// حالة جديدة من أي حد لازم تبان من غير ما المستخدم يعمل pull-to-refresh.
  ///
  /// الاشتراك على `statuses` بس (الإنشاء والحذف)؛ RLS بتتحكم في اللي
  /// بيوصل للمشترك، فمفيش صفوف مش مسموح له بيها بتتبعت. أي حدث بيجمّع
  /// إعادة قراءة واحدة بعد لحظة قصيرة بدل قراءة لكل حدث.
  void _subscribeRealtime() {
    try {
      // اسم القناة فريد لكل شريط: نفس الاسم في نفس اللحظة (شريط بيتبني
      // وشريط قديم لسه بيقفل) بيرجع «tried to subscribe multiple times».
      final topic = 'statuses-live-${DateTime.now().microsecondsSinceEpoch}';
      _channel = Supabase.instance.client
          .channel(topic)
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'statuses',
            callback: (_) => _scheduleReload(),
          )
          // صاحب الحالة اللي بيغيّر خصوصيته (everyone/contacts/nobody) لازم
          // تتطبق فورًا عند الناس التانية: RLS بتخفي الصفوف بس الشريط عندهم
          // بيفضل شايل الحالات اللي اتقرت قبل التغيير لحد إعادة قراءة.
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'privacy_settings',
            callback: (_) => _scheduleReload(),
          )
          // نفس الإشارة على قناة broadcast: RLS بتمنع المشترك إنه يقرا صف
          // خصوصية حد تاني، فالإشارة اللي بتوصل للناس التانية بتبعت من
          // جهاز صاحب الحالة نفسه (شوف SupabaseChatRepository.savePrivacySettings).
          .onBroadcast(
            event: statusPrivacyChangedEvent,
            callback: (_) => _scheduleReload(),
          )
          .subscribe();
    } catch (_) {
      // من غير Supabase (اختبار) أو لو realtime مش متاح: التحديث اليدوي
      // والـrefreshTick زي ما هما.
    }
  }

  void _scheduleReload() {
    if (!mounted) return;
    _reloadDebounce?.cancel();
    _reloadDebounce = Timer(const Duration(milliseconds: 600), () { // design-lint: ok (مؤقت أو مهلة، مش حركة)
      if (mounted) unawaited(_load(silent: true));
    });
  }

  @override
  void dispose() {
    _reloadDebounce?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      unawaited(channel.unsubscribe());
    }
    super.dispose();
  }

  @override
  void didUpdateWidget(StatusTray oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshTick != widget.refreshTick) {
      unawaited(_load(silent: true));
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final feed = await widget.repository.loadFeed();
      // الكتم محلي ومش حرج: لو التخزين مش متاح (اختبار، جهاز جديد) الشريط
      // بيتعرض عادي من غير انتظار.
      var muted = <String>{};
      try {
        muted =
            await widget.repository.mutedAuthorIds().timeout(statusDur1500ms);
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

  Future<void> _toggleMute(StatusGroup group) async {
    final nowMuted = !_muted.contains(group.author.id);
    await widget.repository.setAuthorMuted(group.author.id, nowMuted);
    if (!mounted) return;
    setState(() {
      if (nowMuted) {
        _muted = <String>{..._muted, group.author.id};
      } else {
        _muted = <String>{..._muted}..remove(group.author.id);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: statusDur4s,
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
    await showAppSheet<void>(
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

  /// عنوان اختياري فوق الشريط. الشاشة اللي بتحط الشريط هي اللي بتقرر
  /// تعرضه ولا لأ، فمفيش تغيير في سلوك أي شاشة قائمة.
  Widget _withHeader(BuildContext context, Widget child) {
    final header = widget.header;
    final Widget? above = header ??
        (widget.showTitle
            ? Padding(
                padding: EdgeInsetsDirectional.fromSTEB(
                  context.spacing.lg,
                  context.spacing.md,
                  context.spacing.lg,
                  Space.u6,
                ),
                child: Text(
                  widget.title,
                  style: context.typography.sectionHeader.copyWith(
                    color: statusTokensOf(context).textSecondary,
                  ),
                ),
              )
            : null);
    if (above == null) return child;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[above, child],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final spacing = context.spacing;
    final sizes = context.sizes;
    final arranged = _arranged();
    final mine = arranged.mine;
    final all = <StatusGroup>[
      ...arranged.unread,
      ...arranged.seen,
      ...arranged.muted,
    ];

    if (_error != null && _feed.isEmpty) {
      // فشل تحميل الشريط: صف واضح فيه أيقونة تحذير وزرار «جرّب تاني»،
      // مش نص رمادي في نص الشاشة.
      return Padding(
        padding: EdgeInsetsDirectional.fromSTEB(
          spacing.lg,
          spacing.sm,
          spacing.lg,
          spacing.sm,
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.error_outline,
                size: sizes.iconSm, color: context.colors.warning),
            SizedBox(width: spacing.sm),
            Expanded(
              child: Text(
                _error!,
                style: context.typography.meta,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            SizedBox(width: spacing.sm),
            TextButton(
              onPressed: () => unawaited(_load()),
              child: const Text('جرّب تاني'),
            ),
          ],
        ),
      );
    }

    if (_loading && _feed.isEmpty) {
      return _withHeader(
        context,
        SizedBox(height: Space.u108, child: _StripSkeleton(tokens: t)),
      );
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
          width: sizes.borderWidth,
          height: sizes.touchTargetMin,
          margin: EdgeInsets.symmetric(horizontal: spacing.xs),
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

    // ارتفاع الشريط من التوكنز: مسافة فوق + حلقة الحالة + فراغ + سطر
    //
    // سطر الاسم بيكبر مع إعداد حجم الخط، فالارتفاع يزيد بنفس الزيادة بدل ما
    // يفضل ثابت والاسم يتقص (كان بيفضل u108 فبيطلع overflow ٢px على 2.0).
    final extra =
        MediaQuery.textScalerOf(context).scale(Space.u16) - Space.u16;
    final Widget strip = SizedBox(
      // المواصفة: شريط الحالات u108 (أفاتار 52 + الحلقة + الاسم).
      height: Space.u108 + extra,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsetsDirectional.only(
          top: spacing.md,
          bottom: spacing.sm,
          start: spacing.lg,
          end: spacing.lg,
        ),
        itemCount: children.length,
        separatorBuilder: (_, __) => SizedBox(width: spacing.md),
        itemBuilder: (context, index) => children[index],
      ),
    );
    return _withHeader(context, strip);
  }
}

/// عرض خانة واحدة في الشريط: حلقة ٦٤ + فراغ للاسم.
const double _tileWidth = 68;

/// أفاتار العنصر جوّه حلقة الحالة.
///
/// `UserAvatar` هو مصدر صورة البروفايل الوحيد في التطبيق: بيحل مسار
/// التخزين من `AvatarStore`/`MediaCache` وبيرسم الافتراضي الرمادي لو مفيش
/// صورة أو لسه بتتحمل. الحلقة لو رسمت المسار بنفسها بتسيب دايرة فاضية
/// جوّاها — وده اللي كان بيخلي صور الشريط تختفي.
Widget _avatar({required String name, required String uid, String? path}) {
  return UserAvatar(
    name: name,
    uid: uid,
    path: path,
    radius: StatusRing.avatarDiameter(Sizes.avatarLg) / 2,
  );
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
      width: _tileWidth,
      // من غير حالة نشطة: أي لمسة على العنصر تفتح شاشة النشر.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? null : onAdd,
        child: Column(
          children: <Widget>[
            SizedBox(
              // نفس قطر حلقة بقية الشريط: الأفاتار ٥٤ جوّه ٦٤. كان
              // avatarMd (٥٢) فحلقة «حالتي» كانت أصغر من الباقي.
              width: Sizes.avatarLg,
              height: Sizes.avatarLg,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Semantics(
                    button: true,
                    label: active ? 'حالتي' : 'إضافة حالة',
                    child: GestureDetector(
                      onTap: onOpen,
                      child: _MineRing(
                        me: me,
                        avatarImage: avatarImage,
                        avatar: avatarImage == null
                            ? _avatar(
                                name: me.displayName.isEmpty
                                    ? me.username
                                    : me.displayName,
                                uid: me.id,
                                path: me.avatarUrl,
                              )
                            : null,
                        latest: latest,
                        style: active
                            ? StatusRingStyle.unseen
                            : StatusRingStyle.muted,
                      ),
                    ),
                  ),
                  // الشارة على حافة الدايرة (٤٥°) مش فوق محتواها: مركزها على
                  // نصف قطر الحلقة (٦٤/٢) وقطرها ٢٢، فإزاحة ٦ برة الصندوق.
                  // هدف اللمس ٤٨ حتى لو الدايرة المرئية ٢٢: الإزاحة اتظبطت
                  // عشان مركز الدايرة يفضل في نفس المكان بالظبط.
                  PositionedDirectional(
                    bottom: -14,
                    end: -14,
                    child: GestureDetector(
                      onTap: onAdd,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: Sizes.touchTargetMin,
                        height: Sizes.touchTargetMin,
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
            const SizedBox(height: Space.u6),
            // النص بيتصغّر لو أطول من خانة الشريط بدل ما يتقص من حافة
            // اليمين (كان بيتقطع مع الخط الاحتياطي أو التكبير).
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                active ? 'حالتي' : 'إضافة حالة',
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                // خط التطبيق نفسه (Cairo) بدل TextStyle عريان.
                style: context.typography.meta.copyWith(
                  fontSize: statusFont12,
                  height: 1.33,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: active ? t.textPrimary : t.textSecondary,
                ),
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
    this.avatar,
  });

  final AppUser me;
  final ImageProvider? avatarImage;
  final Widget? avatar;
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
        avatar: avatar,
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
              child: item.isVideo && (item.mediaPath ?? '').isNotEmpty
                  ? _ThumbVideo(item: item)
                  : item.isImage && (item.mediaPath ?? '').isNotEmpty
                      ? StatusImage(
                          path: item.mediaPath!,
                          fit: BoxFit.cover,
                          errorWidget: const _ThumbFallback(),
                        )
                      : item.isText
                          ? _ThumbText(item: item)
                          : const _ThumbFallback(),
            ),
          ),
        ],
      ),
    );
  }
}

/// معاينة حالة **نصية** جوه الدايرة: أول كلمتين بخط صغير على لون الحالة.
///
/// زي واتساب: النص هو معاينة الحالة نفسها مش بديل أفاتار. المهم إنه يفضل
/// صغير: بنلغي تكبير الخط جوه الدايرة عشان مع تكبير 2.0 ما يطلعش نص ضخم
/// بيخرج من الدايرة.
class _ThumbText extends StatelessWidget {
  const _ThumbText({required this.item});

  final StatusItem item;

  @override
  Widget build(BuildContext context) {
    final words =
        item.displayText.trim().split(RegExp(r'\s+')).take(2).join(' ');
    return ColoredBox(
      color: Color(item.backgroundColor ?? statusBackgroundColors.first),
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Padding(
            padding: const EdgeInsets.all(Space.u3),
            child: Text(
              words,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textDirection: statusTextDirection(words),
              style: const TextStyle(
                fontSize: statusFont9,
                height: 1.15,
                color: statusMatWhite,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// مصغّر حالة **فيديو** جوه الدايرة: أيقونة تشغيل والمدة.
///
/// مش عنصر فيديو حقيقي: على الويب الفيديو عنصر HTML بيتحط فوق الكانفس
/// والقص الدائري مش بيتطبق عليه، فكان بيطلع مربع فوق الدايرة. البوستر
/// الحقيقي محتاج نخزّن فريم وقت النشر — ده الخطوة الجاية.
class _ThumbVideo extends StatelessWidget {
  const _ThumbVideo({required this.item});

  final StatusItem item;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final ms = item.durationMs;
    // المدة من الثواني الكاملة: 59.6ث بتبقى «1:00» مش «0:60».
    final total = ms == null ? 0 : (ms / 1000).round();
    final duration =
        '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
    return ColoredBox(
      color: t.surfaceSubtle,
      child: Center(
        child: MediaQuery.withNoTextScaling(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.play_arrow_rounded,
                size: 24,
                color: t.textSecondary,
              ),
              if (ms != null && ms > 0)
                Text(
                  statusDurationLabel(ms),
                  style: TextStyle(
                    fontSize: statusFont9,
                    height: 1.1,
                    color: t.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// بديل لما مفيش صورة أصلاً: دايرة رمادية وأيقونة شخص رمادية.
class _ThumbFallback extends StatelessWidget {
  const _ThumbFallback();

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    return ColoredBox(
      color: t.surfaceSubtle,
      child: Center(
        child: Icon(Icons.person, size: Sizes.iconXl, color: t.textSecondary),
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
      ..strokeWidth = Sizes.storyRingWidth
      ..color = color;
    canvas.drawCircle(
      Offset(size.width / 2, size.height / 2),
      (size.width - Sizes.storyRingWidth) / 2,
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
    final name =
        group.author.displayName.isEmpty ? 'مستخدم' : group.author.displayName;

    return SizedBox(
      width: _tileWidth,
      child: Column(
        children: <Widget>[
          SizedBox(
            width: Sizes.avatarLg,
            height: Sizes.avatarLg,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Semantics(
                  button: true,
                  label: 'حالة $name',
                  child: GestureDetector(
                    onTap: onTap,
                    onLongPress: onLongPress,
                    child: StatusRing(
                      initial: group.author.initial,
                      seed: name,
                      avatarUrl: group.author.avatarUrl,
                      avatarImage: avatarImage,
                      avatar: avatarImage == null
                          ? _avatar(
                              name: name,
                              uid: group.author.id,
                              path: group.author.avatarUrl,
                            )
                          : null,
                      style: style,
                      segmentCount: group.items.length,
                    ),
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
          const SizedBox(height: Space.u6),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textDirection: statusTextDirection(name),
            textAlign: TextAlign.center,
            style: context.typography.meta.copyWith(
              fontSize: statusFont12,
              height: 1.33,
              fontWeight: style == StatusRingStyle.unseen
                  ? FontWeight.w600
                  : FontWeight.w400,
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
      padding: const EdgeInsetsDirectional.fromSTEB(
          Space.u16, Space.u12, Space.u16, Space.u10),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(width: Space.u12),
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
          const SizedBox(height: Space.u6),
          Container(
            width: 44,
            height: 10,
            decoration: BoxDecoration(
              color: tokens.surfaceSubtle,
              borderRadius: BorderRadius.circular(Radii.r4),
            ),
          ),
        ],
      ),
    );
  }
}
