import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../design/app_motion.dart';

import '../../domain/models/app_user.dart';
import '../../data/status_privacy_signal.dart';
import '../../domain/models/status.dart';
import '../../data/status_repository.dart';
import '../../theme/app_theme.dart';
import 'status_composer_screen.dart';
import 'status_ring.dart';
import '../../design/text/text_direction.dart';
import '../../theme/status_tokens.dart';
import 'status_viewer_screen.dart';
import '../common/user_avatar.dart';
import '../../theme/tokens.dart';
import '../../core/timeouts.dart';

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
    this.loadTimeout = Timeouts.statusLoad,
    this.title = 'شريط الحالات',
    this.maxHeight,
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

  /// أقصى وقت لقراءة الشريط. طلب معلّق بيسيب الشريط على سكيليتون للأبد.
  final Duration loadTimeout;

  /// أقصى ارتفاع متاح للشريط في المكان اللي هو فيه.
  ///
  /// `null` = الارتفاع الأصلي (١٦٠ + حشو القايمة + العنوان)، وده اللي كل
  /// الشاشات بتاخده غير قايمة المحادثات. لو محدد، الشريط بيسيب مساحة
  /// القايمة اللي تحته:
  ///  • مساحة أقل من [minHeight] → بيرجع فاضي (بيختفي).
  ///  • مساحة أقل من الارتفاع الكامل → الوضع المضغوط: من غير عنوان،
  ///    وخانة أقصر (بين ٨٤ و١٢٠).
  ///  • غير كده → الشكل الأصلي زي ما هو.
  final double? maxHeight;

  /// أقل ارتفاع بيشتغل بيه الشريط: خانة مفيدة + حشو القايمة فوق/تحت.
  static const double minHeight =
      StatusRingTokens.minTileHeight + Space.u12 + Space.u8;

  @override
  State<StatusTray> createState() => StatusTrayState();
}

class StatusTrayState extends State<StatusTray> {
  StatusFeed _feed = const StatusFeed.empty();
  Set<String> _muted = <String>{};
  bool _loading = true;
  String? _error;

  /// آخر حالة اتنشرت من الشريط.
  ///
  /// نفس سبب النسخة اللي في صفحة «التحديثات»: الشريط بيتبني من قراءة
  /// السيرفر، ولو القراءة رجعت قايمة أقدم من الحالة اللي لسه اتنشرت،
  /// خانة «حالتي» كانت بتبقى «إضافة حالة» ودوسة عليها بتفتح شاشة نشر
  /// جديدة فاضية بدل عارض الحالة المنشورة.
  StatusItem? _justPublished;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  RealtimeChannel? _channel;
  Timer? _reloadDebounce;

  @override
  void initState() {
    super.initState();
    // التنظيف مسؤولية السيرفر (pg_cron كل ساعة) — العميل بيعرض الشغال بس
    // وبيفلتر المنتهي بنفسه لو السيرفر اتأخر لحظة.
    //
    // القراءة بعد أول إطار: الشريط مش شرط لرسم القايمة، وقبل كده كانت
    // طلباته بتتبعت في نفس لحظة طلب القايمة (`boot_snapshot`) — أربع طلبات
    // بتزاحم اللي الشاشة مستنياها. الاشتراك في الريل تايم مش طلب HTTP
    // فبيفضل هنا على طول.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_load());
    });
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
      // القايمة والكتم مستقلين تمامًا (الكتم جدول تاني ومش بيعتمد على أي
      // صف في القايمة) — كانوا ورا بعض، فالوقت كان مجموعهم. دلوقتي
      // الاتنين في نفس الموجة.
      final results = await Future.wait<Object?>([
        widget.repository.loadFeed().timeout(widget.loadTimeout),
        // الكتم مش حرج: لو التخزين مش متاح (اختبار، جهاز جديد) الشريط
        // بيتعرض عادي من غير انتظار.
        widget.repository
            .mutedAuthorIds()
            .timeout(statusDur1500ms)
            .catchError((Object _) => <String>{}),
      ]);
      final feed = results[0] as StatusFeed;
      final muted = (results[1] as Set<String>?) ?? <String>{};
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _muted = muted;
        _error = null;
        _loading = false;
        // القراءة شافت الحالة اللي نشرناها: مبقاش محتاجين النسخة المحلية.
        final published = _justPublished;
        if (published != null &&
            feed.items.any((item) => item.id == published.id)) {
          _justPublished = null;
        }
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
    return (
      mine: _mineWithJustPublished(built.mine),
      unread: unread,
      seen: seen,
      muted: muted,
    );
  }

  /// «حالتي» من القايمة، ومعاها الحالة اللي لسه نشرناها لو القايمة ماشافتهاش.
  StatusGroup? _mineWithJustPublished(StatusGroup? fromFeed) {
    final published = _justPublished;
    if (published == null || published.isExpiredAt(_now)) return fromFeed;
    final items = <StatusItem>[...?fromFeed?.items];
    if (items.any((item) => item.id == published.id)) return fromFeed;
    // الأحدث آخر العنصر (الترتيب في [buildStatusGroups] من الأقدم للأحدث).
    items.add(published);
    return StatusGroup(
      author: fromFeed?.author ??
          StatusAuthor(
            id: widget.me.id,
            displayName: widget.me.displayName,
            avatarUrl: widget.me.avatarUrl,
          ),
      items: items,
      seenIds: fromFeed?.seenIds ?? const <String>{},
    );
  }

  /// «حالتي»: بنقرا الشريط من السيرفر قبل ما نفتح العارض.
  ///
  /// الشريط بيقرا مرة واحدة عند البناء، فلو حالات جديدة اتنشرت من بره
  /// (صفحة التحديثات، جهاز تاني، أو نشر قبل شوية) العارض كان بيفتح على
  /// النسخة القديمة — حالتين بس بدل كل الحالات، ومفيش تنقّل لآخرها.
  Future<void> _openMine() async {
    // الخانة اللي المستخدم داس عليها كانت عارضة «حالتي»، يعني هي شايفة حالة
    // فعلًا. القراءة الجديدة ممكن ترجع قايمة مفيهاش حالتي (تأخير لحظة،
    // RLS، أو فشل صامت)، ووقتها كان بيفتح **شاشة نشر فاضية** بدل حالة
    // المستخدم — دوسة على «حالتي» بتنتهي بـ«حالة جديدة ٠/٧٠٠».
    // القرار بيتاخد من اللي الخانة كانت بتقوله، مش من قراءة تانية ممكن
    // تكون أقدم.
    final StatusGroup? shown = _arranged().mine;
    await _load(silent: true);
    if (!mounted) return;
    final group = _arranged().mine ?? shown;
    if (group == null) {
      await _openComposer();
      return;
    }
    await _openViewer(<StatusGroup>[group], 0);
  }

  Future<void> _openComposer() async {
    final published = await Navigator.of(context).push<StatusItem>(
      appVerticalPageRoute<StatusItem>(
        (_) => StatusComposerScreen(repository: widget.repository),
      ),
    );
    if (!mounted || published == null) return;
    // الحالة اللي اتنشرت بتتحفظ محليًا قبل القراءة: «حالتي» لازم تفتح
    // عارضها في نفس اللحظة، مش تستنى السيرفر يرجّعها.
    setState(() => _justPublished = published);
    await _load(silent: true);
  }

  Future<void> _openViewer(List<StatusGroup> groups, int index) async {
    if (groups.isEmpty) return;
    // «إضافة حالة جديدة» جوه العارض بتقفل العارض وتطلب من هنا تفتح النشر،
    // عشان الشريط يقدر يحدّث نفسه بعد ما الحالة تتنشر.
    var wantsNewStatus = false;
    await Navigator.of(context).push<void>(
      appScalePageRoute<void>(
        (_) => StatusViewerScreen(
          groups: groups,
          initialGroup: index,
          repository: widget.repository,
          meId: widget.me.id,
          // نفس قاعدة الشريط: ساعة السيرفر سقف، وإلا العارض يقفل فورًا
          // على جهاز ساعته مقدّمة.
          now: () => serverAnchoredNow(
              _feed.items, widget.now?.call() ?? DateTime.now()),
          onNewStatus: () => wantsNewStatus = true,
        ),
        from: 0.92,
      ),
    );
    if (!mounted) return;
    if (wantsNewStatus) {
      await _openComposer();
      return;
    }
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
  Widget _withHeader(BuildContext context, Widget child,
      {bool withTitle = true}) {
    final header = widget.header;
    final Widget? above = header ??
        (widget.showTitle && withTitle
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

    // ارتفاع الشريط محسوب من المساحة اللي الأب سايبها. العنوان بيتشال الأول
    // (أرخص حاجة)، بعدين الشريط بيختفي عشان القايمة ما تفضلش ١٥px على
    // شاشة ٣٢٠×٥٦٨.
    final double? budget = widget.maxHeight;
    final bool compact = budget != null &&
        budget < StatusRingTokens.tileHeight + spacing.md + spacing.sm;
    final double planned = budget == null || !compact
        ? StatusRingTokens.tileHeight
        : (budget - spacing.md - spacing.sm).clamp(
            StatusRingTokens.minTileHeight,
            StatusRingTokens.compactTileHeight,
          );
    // الخانة بقت بمقاس محتواها (٩٦ عند تكبير خط ١.٠)، فتكبير الخط لازم
    // يكبّرها: الاسم سطرين تحت الحلقة، ولو الخانة فضلت ٩٦ مع textScale
    // 2.0 الاسم بيتقطع برّه الخانة (overflow). بنحسب الارتفاع المطلوب من
    // الخط الفعلي بعد التكبير وناخد الأكبر.
    final double labelLine =
        MediaQuery.textScalerOf(context).scale(statusFont12) * 1.33;
    // ceil لكل سطر: المحرّك بيقرّب ارتفاع السطر لأعلى، فـ٣١٫٩٢ بتتحسب
    // ٣٢ — من غير التقريب ده الشريط بيطلع ناقص ٠٫١٦px (overflow).
    final double needed = StatusRingTokens.size +
        Space.u6 +
        labelLine.ceilToDouble() * 2;
    final double tileHeight = needed > planned ? needed : planned;
    final double stripHeight = tileHeight + spacing.md + spacing.sm;
    if (budget != null && budget < stripHeight) {
      return const SizedBox.shrink();
    }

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
        withTitle: !compact,
        SizedBox(
          height: stripHeight,
          child: _StripSkeleton(tokens: t),
        ),
      );
    }

    final unread = arranged.unread;
    final seen = arranged.seen;
    final muted = arranged.muted;
    // فاصل رأسي قبل المكتومين، بس لو فيه مكتومين.
    final hasMutedDivider = muted.isNotEmpty;

    Widget personTile(StatusGroup group, StatusRingStyle style) => _PersonTile(
          group: group,
          avatarImage: widget.avatarImages?[group.author.id],
          style: style,
          height: tileHeight,
          onTap: () => unawaited(_openViewer(all, all.indexOf(group))),
          onLongPress: () => unawaited(_showMiniSheet(group)),
        );

    // الخانات بتتبني في itemBuilder مش قبل الـListView: القايمة الأفقي
    // بتأجّل الرسم بس، فبناء قايمة `children` كاملة كان بيعمل widget لكل
    // حد عنده حالة مع كل إعادة بناء للشريط — واللي بيحصل مع كل تحديث
    // لقايمة المحادثات اللي شايلاه.
    final itemCount = 1 +
        unread.length +
        seen.length +
        (hasMutedDivider ? 1 : 0) +
        muted.length;

    Widget tileAt(int index) {
      if (index == 0) {
        return _MineTile(
          me: widget.me,
          avatarImage: widget.avatarImages?[widget.me.id],
          mine: mine,
          height: tileHeight,
          onOpen: () => unawaited(_openMine()),
          onAdd: () => unawaited(_openComposer()),
        );
      }
      var i = index - 1;
      if (i < unread.length) {
        return personTile(unread[i], StatusRingStyle.unseen);
      }
      i -= unread.length;
      if (i < seen.length) {
        return personTile(seen[i], StatusRingStyle.seen);
      }
      i -= seen.length;
      if (hasMutedDivider) {
        if (i == 0) {
          return Container(
            width: sizes.borderWidth,
            height: sizes.touchTargetMin,
            margin: EdgeInsets.symmetric(horizontal: spacing.xs),
            color: t.divider,
          );
        }
        i -= 1;
      }
      return personTile(muted[i], StatusRingStyle.muted);
    }

    // ارتفاع الشريط = ارتفاع الخانة من الـAPK (160dp لـ`status_tile_layout`)
    // + حشو القايمة فوق/تحت (12/8) — من غير الحشو الخانة بتتصغّر لـ140.
    // الخانة نفسها `height: StatusRingTokens.tileHeight`، فالمجموع مش تقديري.
    final Widget strip = SizedBox(
      height: stripHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsetsDirectional.only(
          top: spacing.md,
          bottom: spacing.sm,
          start: spacing.lg,
          end: spacing.lg,
        ),
        itemCount: itemCount,
        // الفراغ بين الخانات = `layout_marginEnd` بتاع الخانة في الـAPK (6dp).
        separatorBuilder: (_, __) => const SizedBox(width: Space.u6),
        itemBuilder: (context, index) => tileAt(index),
      ),
    );
    return _withHeader(context, strip, withTitle: !compact);
  }
}

/// عرض خانة واحدة في الشريط: حلقة ٥٦ + فراغ للاسم.
///
/// ٦٨ كان ضيّق: «اختبار ويب» و«حالتي» كانوا بيوصلوا لحافة الخانة، والاسم
/// بيتقص عند الخط الفاصل بين الخانات. ٧٦ بيدي مساحة لاسم عربي عادي،
/// والاسم الأطول بيتصغّر شوية بدل ما يتقص.
/// عرض خانة الحالة — من الـAPK مباشرةً.
///
/// `@id/status_tile_layout` في `res/layout/APKTOOL_RENAMED_0x7f0e014e.xml`:
/// `layout_width = @dimen 0x7f0710a6 = 90dp`، و`layout_height = 160dp`،
/// و`layout_marginEnd = @dimen 0x7f070fe8 = 6dp`.
/// كان ٧٦ (اجتهاد لتوفير مساحة اسم عربي) — الفرق ١٤dp كان بيقص الاسم بدري.
const double _tileWidth = 90;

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
    this.height = StatusRingTokens.tileHeight,
    required this.onOpen,
    required this.onAdd,
  });

  final AppUser me;
  final ImageProvider? avatarImage;
  final StatusGroup? mine;
  final double height;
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
      height: height,
      // من غير حالة نشطة: أي لمسة تفتح شاشة النشر. ومع حالة نشطة: أي لمسة
      // تفتح حالتي. كان `onTap: null` وقت وجود حالة، فاسم «حالتي» تحت
      // الحلقة كان منطقة ميتة (الحلقة بس هي اللي بتفتح).
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: active ? onOpen : onAdd,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            SizedBox(
              // نفس قطر حلقة بقية الشريط: ٥٦ (الأفاتار ٤٦ جوّه ٥٦).
              width: StatusRingTokens.size,
              height: StatusRingTokens.size,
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
                        style: active
                            ? StatusRingStyle.unseen
                            : StatusRingStyle.muted,
                        // قطاع لكل حالة (بحد أقصى ٨ زي واتساب): الحلقة
                        // كانت صلبة دايمًا حتى لو فيه خمس حالات.
                        segmentCount: group?.items.length ?? 1,
                      ),
                    ),
                  ),
                  // الشارة على حافة الدايرة (٤٥°) مش فوق محتواها: قطرها
                  // المرئي ٢٢ وهدف اللمس ٤٨، فإزاحة ١٤ بتخلّي مركزها ١٠dp
                  // جوّه من حافة حلقة ٥٦ (نقطة ٤٥° عند ٨.٢dp).
                  // هدف اللمس ٤٨ حتى لو الدايرة المرئية ٢٢: الإزاحة اتظبطت
                  // عشان مركز الدايرة يفضل في نفس المكان بالظبط.
                  PositionedDirectional(
                    bottom: -14,
                    end: -14,
                    child: Semantics(
                      button: true,
                      label: 'إضافة حالة',
                      child: GestureDetector(
                        onTap: onAdd,
                        behavior: HitTestBehavior.opaque,
                        // هدف اللمس ٣٦ مش ٤٨: مربع ٤٨ كان بيمتد لحد مركز
                        // الحلقة (٢٨,٢٨) فيغطي زر «حالتي» — قارئ الشاشة كان
                        // بيقول إن «حالتي» مغطاة (covered by flt-semantic-node)،
                        // والضغط في نص الأفاتار كان بيفتح «إضافة حالة» بدل
                        // عارض حالتي. ٣٦ بتسيب مركز الحلقة حر، والشكل ما
                        // اتغيّرش (الدايرة ٢٢ في نفس مكانها بالظبط).
                        child: SizedBox(
                        width: 36,
                        height: 36,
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
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.u6),
            // سطرين وبعدها «…» زي `@id/contact_name` في الـAPK.
            Text(
              active ? 'حالتي' : 'إضافة حالة',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
                // خط التطبيق نفسه (Cairo) بدل TextStyle عريان.
                style: context.typography.meta.copyWith(
                  fontSize: statusFont12,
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

/// حلقة «حالتي»: أفاتار المستخدم جوه حلقة كاملة زي باقي الشريط.
///
/// كانت بتعرض مصغّر آخر حالة، ومع حالة نصية المصغّر بيطلع كلمتين بخط ٩
/// جوه دايرة ٤٦ — اللي بيبان للمستخدم كنقطة صغيرة مش أفاتار. والحلقة
/// بتبان «مش متفرج» لما يكون فيه حالة نشطة.
class _MineRing extends StatelessWidget {
  const _MineRing({
    required this.me,
    required this.style,
    this.segmentCount = 1,
    this.avatarImage,
    this.avatar,
  });

  final AppUser me;
  final ImageProvider? avatarImage;
  final Widget? avatar;
  final StatusRingStyle style;

  /// عدد الحالات: قطاع لكل واحدة في الحلقة.
  final int segmentCount;

  @override
  Widget build(BuildContext context) {
    return StatusRing(
      segmentCount: segmentCount,
      initial: me.initial,
      seed: me.displayName.isEmpty ? me.username : me.displayName,
      avatarUrl: me.avatarUrl,
      avatarImage: avatarImage,
      avatar: avatar,
      style: style,
    );
  }
}

/// عنصر شخص عنده حالات.
class _PersonTile extends StatelessWidget {
  const _PersonTile({
    required this.group,
    required this.style,
    this.avatarImage,
    this.height = StatusRingTokens.tileHeight,
    required this.onTap,
    required this.onLongPress,
  });

  final StatusGroup group;
  final StatusRingStyle style;
  final ImageProvider? avatarImage;
  final double height;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    final name =
        group.author.displayName.isEmpty ? 'مستخدم' : group.author.displayName;

    return SizedBox(
      width: _tileWidth,
      height: height,
      // الخانة كلها هدف لمس — زي `@id/status_tile_layout` في الـAPK، وهو
      // الـFrameLayout اللي بيستقبل الدوس/الضغط المطول على الخانة بحالها.
      // قبل كده الجيستشر كان على الحلقة بس، فاسم الشخص (النص تحت الحلقة)
      // كان منطقة ميتة: دوس عليه مكنش بيفتح العارض ولا الضغط المطول بيفتح
      // المنيو، بينما خانة «حالتي» كانت شغالة — سلوك متضارب في نفس الشريط.
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        // المحتوى في نص الخانة: الخانة ١٦٠ من الـAPK، والحلقة + الاسم
        // ~١١٨، فالفرق يتوزّع فوق وتحت بدل ما يفضل كله تحت الاسم.
        child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          SizedBox(
            // قطر الحلقة من التوكن (٥٦)، مش avatarLg (٦٤): الصندوق ٦٤ كان
            // بيسيب ٤dp فاضي حوالين الحلقة فيخليها أصغر من خانة «حالتي».
            width: StatusRingTokens.size,
            height: StatusRingTokens.size,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                Semantics(
                  button: true,
                  label: 'حالة $name',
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
          // الاسم سطرين وبعدها «…» — زي `@id/contact_name` في الـAPK
          // (`maxLines="2"` + `ellipsize="end"`)، بدل التصغير لحافة الخانة.
          Text(
            name,
            maxLines: 2,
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
            width: StatusRingTokens.size,
            height: StatusRingTokens.size,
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
