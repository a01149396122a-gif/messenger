import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import '../../design/widgets/app_empty_state.dart';

import '../../domain/models/app_user.dart';
import '../../data/status_repository.dart';
import '../../design/app_motion.dart';
import '../../theme/tokens.dart';
import '../common/user_avatar.dart';
import 'status_composer_screen.dart';
import '../../domain/models/status.dart';
import 'status_viewer_screen.dart';
import '../../core/timeouts.dart';

/// تبويب «التحديثات»: صفحة كاملة للحالات — حالتي، الحالات الجديدة،
/// والشوهدت مؤخرًا. بدل الشريط الأفقي اللي كان فوق قائمة المحادثات.
class StatusPage extends StatefulWidget {
  const StatusPage({
    super.key,
    required this.repository,
    required this.me,
    this.refreshTick = 0,
    this.now,
    this.loadTimeout = Timeouts.statusLoad,
    this.pollInterval = Timeouts.statusPoll,
    this.idleTimeout = Timeouts.statusIdle,
  });

  final StatusRepository repository;
  final AppUser me;
  final int refreshTick;
  final DateTime Function()? now;

  /// أقصى وقت لقراءة الشريط. طلب معلّق من غير مهلة كان بيسيب التبويب على
  /// سبينر للأبد — المستخدم بيشوف شاشة «فاضية» ومفيش خطأ ولا زرار إعادة.
  final Duration loadTimeout;

  /// الفاصل بين قراءات الفيد التلقائية.
  ///
  /// مفيش اشتراك realtime على جدول الحالات، فمن غير ده الصف الجديد كان
  /// بيظهر بس بعد سحب للأسفل أو تغيير تبويب — المستخدم يفتح «التحديثات»
  /// ويفضل شايف قايمة قديمة وهي واقفة قدامه. القراءة ساكتة (مفيش سبينر).
  ///
  /// **٦٠ ثانية، مش أقل:** عبدالله بيشتكي من استهلاك النت. في أسوأ حالة
  /// (التاب مفتوح والمستخدم بيتفاعل) = **٦٠ طلب في الساعة**، وبعد
  /// [idleTimeout] من غير لمس بيقف خالص (صفر). وانت في تاب تاني الشاشة
  /// بتتشال أصلًا (chat_list_screen بيعمل StatusPage بس لما _tab == 1)،
  /// وبره التطبيق المؤقّت بيقف — فالحساب ده سقف مش متوسط.
  final Duration pollInterval;

  /// بعد قد إيه من غير لمس بنوقف القراءة الدورية. الشاشة اللي قدام المستخدم
  /// من غير أي تفاعل مفيش داعي تسأل السيرفر كل دقيقة.
  final Duration idleTimeout;

  @override
  State<StatusPage> createState() => _StatusPageState();
}

class _StatusPageState extends State<StatusPage> with WidgetsBindingObserver {
  StatusFeed _feed = const StatusFeed.empty();
  bool _loading = true;
  String? _error;

  /// مؤقّت التحديث التلقائي، وحراسة ضد قراءتين في نفس الوقت (المؤقّت
  /// والسحب مع بعض).
  Timer? _poll;
  bool _fetching = false;
  bool _paused = false;

  /// عدد القراءات المتتالية من غير أي لمس. لما يوصل لسقف
  /// [StatusPage.idleTimeout] بنقفل المؤقّت — شاشة سايبة مفتوحة من غير
  /// تفاعل مفيش داعي تسأل السيرفر كل دقيقة.
  int _pollsSinceTouch = 0;

  /// آخر حالة اتنشرت من الشاشة دي.
  ///
  /// القايمة بتتبني من قراءة السيرفر، والقراءة ممكن ترجع قايمة أقدم من
  /// الحالة اللي لسه اتنشرت (تأخير لحظة بعد النشر، أو قراءة فشلت والقديم
  /// فاضل في الذاكرة). ساعتها `mine` بتفضل null، وصف «حالتي» كان بيبقى
  /// «إضافة حالة» ودوسة عليه بتفتح شاشة نشر جديدة فاضية بدل عارض الحالة
  /// اللي المستخدم لسه ناشرها. بنحتفظ بالحالة هنا لحد ما القراءة تشوفها.
  StatusItem? _justPublished;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    _startPolling();
  }

  /// عدد القراءات المسموح بيها من غير لمس = idleTimeout / pollInterval.
  int get _maxIdlePolls {
    final int n = widget.idleTimeout.inMilliseconds ~/
        widget.pollInterval.inMilliseconds;
    return n < 1 ? 1 : n;
  }

  void _startPolling() {
    _poll?.cancel();
    _pollsSinceTouch = 0;
    _poll = Timer.periodic(widget.pollInterval, (_) {
      if (_paused) return;
      if (_pollsSinceTouch >= _maxIdlePolls) {
        _poll?.cancel();
        _poll = null;
        return;
      }
      _pollsSinceTouch++;
      unawaited(_load(silent: true));
    });
  }

  /// أي لمس/سحب جوه الصفحة بيرجّع المؤقّت لو كان واقف بالخمول.
  void _touch() {
    _pollsSinceTouch = 0;
    if (_poll == null && !_paused) _startPolling();
  }

  @override
  void dispose() {
    _poll?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // بره التطبيق مفيش داعي لقراءات: بتاكل نت وبطارية، والنتيجة مش
    // باينة لحد ما المستخدم يرجع. عند الرجوع بنقرا مرة على طول.
    // `hidden` كمان «مش قدام المستخدم»: من غيرها كان الرجوع من hidden
    // بيعتبر «رجع للتطبيق» فيقرا الفيد ويشغّل المؤقّت من جديد — طلب زيادة
    // في كل مرة الشاشة تختفي فيها (اتكشف في تست 98ec3d1e).
    final bool paused = state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden;
    if (paused == _paused) return;
    _paused = paused;
    if (!paused) {
      _startPolling();
      unawaited(_load(silent: true));
    }
  }

  @override
  void didUpdateWidget(covariant StatusPage old) {
    super.didUpdateWidget(old);
    if (old.refreshTick != widget.refreshTick) unawaited(_load(silent: true));
  }

  Future<void> _load({bool silent = false}) async {
    if (_fetching) return;
    _fetching = true;
    if (!silent) setState(() => _loading = true);
    try {
      final feed =
          await widget.repository.loadFeed().timeout(widget.loadTimeout);
      if (!mounted) return;
      setState(() {
        _feed = feed;
        _loading = false;
        _error = null;
        // القراءة شافت الحالة اللي نشرناها: مبقاش محتاجين النسخة المحلية.
        final published = _justPublished;
        if (published != null &&
            feed.items.any((item) => item.id == published.id)) {
          _justPublished = null;
        }
      });
    } catch (error) {
      if (!mounted) return;
      // رسالة عربية مفهومة بدل نص الاستثناء الخام (`'$error'` كان بيرمي
      // «PostgrestException(message: …)» في السجل و«مش قادر» في الشاشة
      // من غير سبب).
      final failure = AppFailure.from(error);
      // `_feed` عمره ما null (بيبدأ `StatusFeed.empty()`)، فالمقارنة
      // القديمة كانت دايمًا true: لا شاشة خطأ ولا سبينر أول تحميل.
      final hadFeed = !_feed.isEmpty;
      setState(() {
        _loading = false;
        _error = failure.message;
      });
      // تحديث ساكت فشل واللي معروض موجود: مانمسحش اللي المستخدم شايفه،
      // بنقول له إن التحديث مكمّلش.
      if (silent && hadFeed) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text(failure.message)),
        );
      }
    } finally {
      _fetching = false;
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
    return (
      mine: _mineWithJustPublished(built.mine),
      unread: unread,
      seen: seen
    );
  }

  /// فتح عارض «حالتي» — أو null لو مفيش حالة منشورة.
  VoidCallback? _mineViewerAction(StatusGroup? mine) {
    if (mine == null) return null;
    return () => _openViewer(
          <StatusGroup>[mine],
          0,
          itemIndex: mine.items.length - 1,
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

  /// الوقت اللي العارض بيحكم بيه: نفس قاعدة الصفحة (ساعة السيرفر كسقف)،
  /// وإلا العارض بيقفل فورًا على جهاز ساعته مقدّمة — الصف بيفتح ويرجع.
  DateTime _viewerNow() =>
      serverAnchoredNow(_feed.items, widget.now?.call() ?? DateTime.now());

  Future<void> _openViewer(
    List<StatusGroup> groups,
    int index, {
    int itemIndex = 0,
  }) async {
    if (groups.isEmpty) return;
    // «إضافة حالة جديدة» جوه العارض بتقفل العارض وتطلب من هنا تفتح النشر،
    // عشان الصفحة تقدر تحدّث قايمتها بعد ما الحالة تتنشر.
    var wantsNewStatus = false;
    await Navigator.of(context).push<void>(
      appScalePageRoute<void>(
        (_) => StatusViewerScreen(
          groups: groups,
          initialGroup: index,
          initialItem: itemIndex,
          repository: widget.repository,
          meId: widget.me.id,
          now: _viewerNow,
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

  @override
  Widget build(BuildContext context) {
    // أي لمس أو سحب جوه الصفحة بيرجّع القراءة الدورية لو كانت وقفت بالخمول.
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _touch(),
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading && _feed.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    // الخطأ بياخد الشاشة بس لما مفيش حاجة معروضة. فشل تحديث فوق بيانات
    // موجودة بيتبلّغ بسناكبار (فوق)، مش بيمسح الحالات من قدام المستخدم.
    if (_error != null && _feed.isEmpty) {
      return Center(
        child: AppEmptyState(
          icon: Icons.cloud_off_rounded,
          title: 'مش قادر أجيب الحالات',
          description: _error!,
          isError: true,
          actionLabel: AppFailure.retryLabel,
          onAction: () async {
            setState(() => _error = null);
            await _load();
          },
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
            // فيه حالة: الصف **وزرار +** يفتحوا العارض. الصف مكتوب عليه
            // «اضغط عشان تشوف حالتك»، فدوسة تنشر تناقض. النشر لسه متاح
            // من جوه العارض نفسه (onNewStatus).
            // مفيش حالة: مفيش حاجة تتعرض، فالدوسة تنشر — زي واتساب.
            onTap: _mineViewerAction(arranged.mine) ?? _openComposer,
            hasStatus: arranged.mine != null,
            onView: _mineViewerAction(arranged.mine),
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
                onTap: () => _openViewer(all, arranged.unread.length + i),
                dimmed: true,
              ),
          ],
          // «مفيش حالات» لما مفيش حاجة خالص — والحالة الشخصية حاجة.
          // قبل كده الشرط كان بينسى `mine`، فتبويب التحديثات كان يقول
          // «مفيش حالات من حد لسه» وانت ناشر حالة.
          // التبويب ده لحالات **جهات الاتصال**؛ حالاتك انت مكانها «حالتي»
          // فوق. فلو مفيش حالات من غيرك، لازم تبقى فيه رسالة واضحة بدل
          // مساحة فاضية — حتى لو انت نفسك ناشر.
          if (arranged.unread.isEmpty && arranged.seen.isEmpty)
            const Padding(
              padding: EdgeInsetsDirectional.fromSTEB(
                  Space.u16, Space.u32, Space.u16, Space.u16),
              child: Text(
                'مفيش تحديثات من جهات اتصالك. لما حد ينشر حالته هتلاقيها هنا.',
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
    final name =
        group.author.displayName.isEmpty ? 'مستخدم' : group.author.displayName;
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
