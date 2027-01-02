import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/models/status.dart';
import '../../data/network_status.dart';
import '../../data/status_media.dart';
import '../../data/status_repository.dart';
import 'status_delete_dialog.dart';
import 'status_image.dart';
import 'status_report_sheet.dart';
import 'status_ring.dart';
import '../../design/text/text_direction.dart';
import '../../theme/status_tokens.dart';
import 'status_reaction_bar.dart';
import 'status_viewers_sheet.dart';
import '../../theme/tokens.dart';
import '../../theme/call_tokens.dart';
import '../common/user_avatar.dart';
import '../../design/widgets/app_menu.dart';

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
    this.initialItem = 0,
    required this.repository,
    required this.meId,
    this.now,
    this.textDuration = statusDur5s,
    this.imageDuration = statusDur7s,
    this.onSaved,
    this.onNewStatus,
    this.avatarImages,
    this.videoBuilder,
  });

  final List<StatusGroup> groups;
  final int initialGroup;

  /// أول حالة تتعرض جوه المجموعة. «حالتي» بتفتح على **الأحدث** مش الأقدم:
  /// الترتيب جوه المجموعة من الأقدم للأحدث، والبدء من ٠ كان بيعرض نص حالة
  /// قديمة (من يومين) بدل اللي المستخدم لسه ناشرها.
  final int initialItem;
  final StatusRepository repository;
  final String meId;
  final DateTime Function()? now;
  final Duration textDuration;
  final Duration imageDuration;

  /// بديل مشغل الفيديو في الاختبارات: بياخد الحالة ودالة «جاهز».
  ///
  /// المشغل الحقيقي بيبلّغ الجاهزية بعد ما يفتح. الاختبار اللي بيفتح العارض
  /// من غير مشغل بيمرّر بديل بينادي `onReady` — العدّاد بيستنى إشارة حقيقية
  /// زي الإنتاج، بدل ما الاختبار يفترض إن الفيديو جاهز من الأول.
  final Widget Function(StatusItem item, VoidCallback onReady)? videoBuilder;

  /// بيتنادى بعد «حفظ على الجهاز» بنجاح (SnackBar عند الشاشة الأم).
  final ValueChanged<String>? onSaved;

  /// «إضافة حالة جديدة» من قائمة ⋮ عند صاحب الحالة.
  ///
  /// العارض بيقفل نفسه بعد النداء، والشاشة الأم هي اللي بتفتح شاشة النشر
  /// (عشان تقدر تحدّث قايمتها بعد ما الحالة تتنشر). من غير الـcallback
  /// العارض بيقفل بس — نفس السلوك القديم.
  final VoidCallback? onNewStatus;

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

  /// ميديا الحالة الحالية بانت على الشاشة؟ مؤقت العرض ما بيمشيش قبل كده:
  /// قبل كده كان بيبدأ والصورة لسه بتحمّل، فالحالة تقفل بعد ٥ ثواني
  /// والشاشة سودا والمستخدم مشافش حاجة.
  bool _mediaReady = true;
  double _dragY = 0;
  bool _chromeVisible = true;

  final TextEditingController _reply = TextEditingController();
  final FocusNode _replyFocus = FocusNode();
  bool _sendingReply = false;
  bool _replyExpanded = false;

  /// حفظ جاري: بيمنع تنزيلين متوازيين لنفس الحالة.
  bool _saving = false;

  /// نسبة تنزيل الحالة اللي بتتحفظ (null = الحجم الكلي مش معروف).
  final ValueNotifier<double?> _saveProgress = ValueNotifier<double?>(null);
  bool _authorMuted = false;

  /// صوت فيديو الحالة على الويب. بيبدأ مقفول لأن المتصفح بيمنع التشغيل
  /// التلقائي بالصوت، والزرار في الهيدر بيفتحه — من غيره حالة الفيديو على
  /// الويب كانت بتتفرج من غير صوت ومفيش أي طريقة تسمعها.
  bool _soundOn = false;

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
      ..addStatusListener(_onProgressStatus);
    _loadMuteState();
    _warmNeighbours();
    NetworkStatus.instance.start();
    // كل فتح بيبدأ بحقل فاضي، حتى لو فيه بقايا من مرة سابقة.
    _reply.clear();
    _replyFocus.addListener(_onReplyFocus);
    // الحالة اللي عدّت مدتها المفروض مش تتفرج: القايمة اللي فتحنا بيها
    // العارض ممكن تكون قديمة (اتحمّلت قبل ما الحالة تنتهي)، أو الحالة
    // تنتهي والعارض مفتوح. لو كلهم منتهيين، العارض بيقفل.
    if (_groups.isNotEmpty) {
      _itemIndex = widget.initialItem
          .clamp(0, _groups[_groupIndex].items.length - 1);
    }
    final firstLive = _firstLiveFrom(_groupIndex, _itemIndex);
    if (firstLive == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      return;
    }
    _groupIndex = firstLive.group;
    _itemIndex = firstLive.item;
    _startCurrent();
  }

  /// آخر حالة مش منتهية من الموضع ([group], [item]) وانت راجع لورا، أو
  /// null لو مفيش ولا واحدة شغالة.
  ///
  /// الرجوع كان بينزل على الحالة اللي قبلها من غير ما يسأل إذا كانت لسه
  /// شغالة، فسحب لليمين كان بيرجّع حالة منتهية للشاشة. نفس [_firstLiveFrom]
  /// بس في الاتجاه التاني.
  ({int group, int item})? _lastLiveFrom(int group, int item) {
    var g = group;
    var i = item;
    while (g >= 0) {
      if (i >= _groups[g].items.length) i = _groups[g].items.length - 1;
      while (i >= 0) {
        if (_groups[g].items[i].expiresAt.isAfter(_now)) {
          return (group: g, item: i);
        }
        i--;
      }
      g--;
      if (g >= 0) i = _groups[g].items.length - 1;
    }
    return null;
  }

  /// أول حالة مش منتهية من الموضع ([group], [item]) وانت ماشي لقدام، أو
  /// null لو مفيش ولا واحدة شغالة.
  ({int group, int item})? _firstLiveFrom(int group, int item) {
    var g = group;
    var i = item;
    while (g < _groups.length) {
      while (i < _groups[g].items.length) {
        if (_groups[g].items[i].expiresAt.isAfter(_now)) {
          return (group: g, item: i);
        }
        i++;
      }
      g++;
      i = 0;
    }
    return null;
  }

  // المستمعين مسمّيين عشان يتشالوا صراحةً في dispose؛ مكنش فيه
  // removeListener/removeStatusListener خالص، فمستمع مجهول بيفضل مربوط
  // بأي notifier مشترك بعد ما الشاشة تقفل.
  void _onProgressStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _next();
  }

  void _onReplyFocus() {
    if (!mounted) return;
    // الحالة بتتحسب من الفوكس نفسه، مش OR مع اللي قبلها: الـOR كانت
    // بتثبّت `_paused` على true أول مرة يتشال الفوكس، والستوري ما بيكملش
    // تاني خالص.
    final bool paused = _replyFocus.hasFocus;
    if (_paused == paused) return;
    setState(() => _paused = paused);
    if (paused) {
      _progress.stop();
    } else {
      _resumeProgress();
    }
  }

  /// بيكمّل المؤقت بس لو الميديا جاهزة (أو الحالة نص).
  void _resumeProgress() {
    if (!_paused && _mediaReady) _progress.forward();
  }

  /// أول فريم من صورة/فيديو الحالة اترسم: من هنا يبدأ العدّاد.
  void _onMediaReady() {
    if (!mounted || _mediaReady) return;
    setState(() => _mediaReady = true);
    _resumeProgress();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _replyFocus.removeListener(_onReplyFocus);
    _progress.removeStatusListener(_onProgressStatus);
    _saveProgress.dispose();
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
      _resumeProgress();
      // الخصوصية بتتغيّر من عند صاحب الحالة وهي مفتوحة عندنا: المحتوى اللي
      // اتقرا مرة بيفضل معروض من الذاكرة حتى لو بقى مش مسموح ليّا أشوفه.
      // بنعيد قراءة الفيد عند الرجوع، ولو الحالة الحالية مش موجودة فيه
      // (اتشالت أو الجمهور اتضيّق) بنقفل العارض.
      unawaited(_revalidateVisibility());
    }
  }

  /// بتتأكد إن الحالة اللي بتتعرض دلوقتي لسه ضمن اللي مسموح ليّا أشوفه.
  /// فشل القراءة (شبكة) مش دليل على إنها اتشالت، فبنرجع من غير ما نقفل حاجة.
  Future<void> _revalidateVisibility() async {
    final String itemId = _item.id;
    final StatusFeed feed;
    try {
      feed = await widget.repository.loadFeed();
    } catch (_) {
      return;
    }
    if (!mounted) return;
    if (feed.items.any((StatusItem i) => i.id == itemId)) return;
    Navigator.of(context).maybePop();
  }

  /// آخر صاحب حالة اتقرا حالته — عشان نقلب على مجموعة تانية نقرا كتمها.
  String? _muteLoadedFor;

  Future<void> _loadMuteState() async {
    if (_groups.isEmpty) return;
    final authorId = _group.author.id;
    final muted = await widget.repository.isAuthorMuted(authorId);
    if (mounted && authorId == _group.author.id) {
      setState(() => _authorMuted = muted);
    }
  }

  /// كتم الشخص اللي بنشوف حالته دلوقتي. كان بيتقرا مرة واحدة عند الفتح،
  /// فلو المستخدم اتنقل لشخص تاني كانت الحالة القديمة هي اللي معروضة
  /// (والقائمة تقول «كتم» وهو مكتوم أصلًا).
  void _refreshMuteState() {
    if (_groups.isEmpty) return;
    final authorId = _group.author.id;
    if (_muteLoadedFor == authorId) return;
    _muteLoadedFor = authorId;
    unawaited(_loadMuteState());
  }

  /// مدة الفيديو الحقيقية من المشغل لما الصف مفيهوش `duration_ms`:
  /// بنظبط مدة شريط التقدم ونكمّل من نفس النقطة.
  void _applyVideoDuration(String itemId, Duration duration) {
    if (!mounted || _groups.isEmpty) return;
    if (_item.id != itemId || !_item.isVideo) return;
    if ((_item.durationMs ?? 0) > 0) return;
    final ms = duration.inMilliseconds.clamp(1000, statusVideoMaxMs);
    final fraction = _progress.value;
    _progress.stop();
    _progress.duration = Duration(milliseconds: ms);
    _progress.value = fraction.clamp(0.0, 0.99);
    if (!_paused && _mediaReady) _progress.forward();
  }

  StatusGroup get _group => _groups[_groupIndex];
  StatusItem get _item => _group.items[_itemIndex];
  bool get _isMine => _group.author.id == widget.meId;

  /// مدة عرض الحالة الحالية.
  ///
  /// الفيديو كان بياخد مدة النص (٥ ثواني) مهما كانت مدته: `duration_ms`
  /// اللي بيتحفظ وقت النشر مكانش بيتقرأ خالص، فالمستخدم يشوف ٥ ثواني من
  /// فيديو ٤٥ ثانية. دلوقتي الفيديو بيمشي على مدته الحقيقية (بحد أقصى
  /// [statusVideoMaxMs])، ولو المدة مش معروفة بنستنى المشغل يقولها.
  Duration get _itemDuration {
    if (_item.isImage) return widget.imageDuration;
    if (_item.isVideo) {
      final ms = _item.durationMs ?? 0;
      if (ms > 0) {
        return Duration(milliseconds: ms.clamp(1000, statusVideoMaxMs));
      }
      return statusVideoFallbackDuration;
    }
    return widget.textDuration;
  }

  void _startCurrent() {
    if (_groups.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
      return;
    }
    _markIfNeeded();
    _refreshMuteState();
    // بنستنى الميديا تبقى جاهزة قبل ما العدّاد يمشي — صورة أو فيديو.
    // الفيديو كان بيبدأ مؤقته وهو لسه بيفتح، فالمستخدم بيخسر أول ثانية أو
    // اتنين من الفيديو (أو بيشوف سبينر والعدّاد بيمشي). إشارة الجاهزية
    // بتيجي من `StatusVideo.onReady` بعد ما المشغل يتفتح، أو لما يفشل —
    // عشان العارض ما يعلّقش لو الفيديو مش هيفتح.
    final waitsForMedia =
        (_item.isImage || _item.isVideo) && (_item.mediaPath ?? '').isNotEmpty;
    _mediaReady = !waitsForMedia;
    _progress
      ..stop()
      ..duration = _itemDuration
      ..value = 0;
    if (!_paused && _mediaReady) _progress.forward();
  }

  void _markIfNeeded() {
    if (_isMine) return;
    final item = _item;
    if (_group.seenIds.contains(item.id) || _marked.contains(item.id)) return;
    _marked.add(item.id);
    // لو التسجيل فشل (شبكة قطعت، أو الحالة اتشالت في نفس اللحظة) بنشيل
    // العلامة: من غير كده المشاهدة كانت بتضيع للسشن كله، والرجوع للحالة
    // ما كانش بيعيد المحاولة، فصاحبها كان بيشوف «صفر مشاهدين» وهو
    // اتفرج عليها.
    unawaited(
      widget.repository.markViewed(item.id).catchError((_) {
        _marked.remove(item.id);
      }),
    );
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
    // بنعدّي الحالات اللي انتهت وهي معروضة بدل ما نعرضها.
    final live = _firstLiveFrom(_groupIndex, _itemIndex + 1);
    if (live == null) {
      _close();
      return;
    }
    setState(() {
      _groupIndex = live.group;
      _itemIndex = live.item;
    });
    _startCurrent();
  }

  void _previous() {
    if (!mounted) return;
    // الرجوع بيعدّي المنتهي كمان، مش بس التقدم.
    final live = _lastLiveFrom(_groupIndex, _itemIndex - 1);
    if (live == null) {
      _startCurrent();
      return;
    }
    setState(() {
      _groupIndex = live.group;
      _itemIndex = live.item;
    });
    _startCurrent();
  }

  void _nextPerson() {
    if (!mounted) return;
    // أول حالة شغالة عند اللي بعده — ولو مفيش، بيدوّر لقدام لحد ما يلاقي
    // حد عنده حالة شغالة، وإلا العارض بيقفل بدل ما يفتح على حالة منتهية.
    final live = _firstLiveFrom(_groupIndex + 1, 0);
    if (live == null) {
      _close();
      return;
    }
    setState(() {
      _groupIndex = live.group;
      _itemIndex = live.item;
    });
    _startCurrent();
  }


  /// «إضافة حالة جديدة»: بنبلّغ الشاشة الأم الأول (هي اللي بتفتح شاشة
  /// النشر وبتحدّث بعدها)، وبعدين نقفل العارض.
  ///
  /// قبل كده كان `onNewStatus: () => _close()` — البند اللي اسمه «إضافة
  /// حالة جديدة» كان بيقفل العارض ويرجّعك للقايمة من غير ما تفتح أي شاشة
  /// نشر، فالمستخدم يدوس عليه ومايحصلش حاجة.
  void _newStatus() {
    widget.onNewStatus?.call();
    _close();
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
      _resumeProgress();
    }
  }

  Future<void> _openViewers() async {
    _setPaused(true);
    await showStatusViewersSheet(
      context,
      repository: widget.repository,
      statusId: _item.id,
      now: widget.now,
      avatarImages: widget.avatarImages,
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
          content: Text('مش قادر أحذف الحالة، جرّب تاني'),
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
    _removeCurrentItem();
  }

  /// بعد الحذف: الحالة بتتشال من القائمة اللي في الذاكرة.
  ///
  /// قبل كده كان العارض بينتقل للحالة اللي بعدها بس الحالة المحذوفة بتفضل
  /// في القائمة، فلو المستخدم رجع بالسحب (يمين) كانت بتظهر تاني وبتفشل في
  /// تحميل ميدياها — حالة ممسوحة بترجع للشاشة.
  void _removeCurrentItem() {
    final group = _group;
    final items = <StatusItem>[...group.items]..removeAt(_itemIndex);
    if (items.isEmpty) {
      _groups.removeAt(_groupIndex);
      if (_groups.isEmpty) {
        _close();
        return;
      }
      if (_groupIndex >= _groups.length) _groupIndex = _groups.length - 1;
      _itemIndex = 0;
      setState(() {});
      _startCurrent();
      return;
    }
    _groups[_groupIndex] = StatusGroup(
      author: group.author,
      items: items,
      seenIds: group.seenIds,
    );
    if (_itemIndex >= items.length) {
      // مسح آخر حالة عند الشخص: نكمّل للي بعده، وإلا نفضل على اللي قبله.
      if (_groupIndex + 1 < _groups.length) {
        _groupIndex++;
        _itemIndex = 0;
      } else {
        _itemIndex = items.length - 1;
      }
    }
    setState(() {});
    _startCurrent();
  }

  Future<void> _save() async {
    if (_saving) return;
    _saving = true;
    final messenger = ScaffoldMessenger.of(context);
    // تنزيل الصورة أو الفيديو ممكن ياخد ثواني: بنعرض مؤشر تقدّم فورًا
    // بالنسبة المئوية، وإلا المستخدم بيدوس تاني وهو فاكر إن الزرار ما اشتغلش
    // (وكل دوسة بتنزيل جديد).
    _saveProgress.value = null;
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(minutes: 5), // design-lint: ok (مهلة عرض، مش حركة)
        content: ValueListenableBuilder<double?>(
          valueListenable: _saveProgress,
          builder: (context, progress, _) {
            final percent =
                progress == null ? '' : ' ${(progress * 100).round()}%';
            return Row(
              children: <Widget>[
                SizedBox(
                  width: Space.u18,
                  height: Space.u18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2, // design-lint: ok (سُمك مؤشر التقدّم، مش حركة)
                    value: progress,
                  ),
                ),
                const SizedBox(width: Space.u12),
                Expanded(
                  child: Text(
                    'بيتم الحفظ…$percent',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
    final String message;
    // النداء ممكن يرمي (الشبكة قطعت وسط التنزيل). من غير الـtry ده كان
    // `_saving` بيفضل true للأبد، فالزرار بيموت والمستخدم مش عارف ليه.
    try {
      message = await widget.repository.saveStatus(
        _item,
        onProgress: (progress) => _saveProgress.value = progress,
      );
    } catch (_) {
      _saving = false;
      if (!mounted) return;
      // «بيتم الحفظ…» ليه مهلة ٥ دقايق؛ لو ما اتشالش، المستخدم يفضل شايف
      // تنزيل شغال بعد ما الحفظ فشل.
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          duration: statusDur3s,
          content: const Text('الحفظ ماحصلش، جرّب تاني'),
        ),
      );
      return;
    }
    _saving = false;
    if (!mounted) return;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        duration: statusDur3s,
        content: Text(message),
      ),
    );
    widget.onSaved?.call(message);
  }

  Future<void> _toggleMute() async {
    // الشخص اللي بنكتمه بيتثبت هنا مرة واحدة. الكتم بينقّل العارض للي
    // بعده (سطر `_nextPerson` تحت)، والـ«تراجع» كان بيقرا `_group.author.id`
    // وقت الضغط — يعني معرّف شخص تاني، فيكتم/يفك كتم اللي انتقلنا ليه.
    final authorId = _group.author.id;
    final authorName = _group.author.displayName;
    bool muted;
    // قبل كده مفيش try هنا: لو الشبكة قطعت، الاستثناء كان بيطلع للسيرفس
    // والمستخدم يشوف القائمة بتتقفل ومفيش أي حاجة حصلت — من غير رسالة
    // ولا طريقة يعرف إن الكتم ماحصلش.
    try {
      muted = await widget.repository.isAuthorMuted(authorId);
      await widget.repository.setAuthorMuted(authorId, !muted);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('الكتم ماحصلش، جرّب تاني')),
      );
      return;
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: statusDur4s,
        content: Text(
          muted
              ? 'تم إلغاء كتم حالات $authorName'
              : 'تم كتم حالات $authorName',
        ),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () => unawaited(_undoMute(authorId, muted)),
        ),
      ),
    );
    if (mounted) setState(() => _authorMuted = !muted);
    if (!muted) _nextPerson();
  }

  /// تراجع الكتم: بيلزق على الشخص اللي الكتم اتعمل عليه بالظبط، حتى لو
  /// العارض اتنقل منه. من غير الـtry، فشل الشبكة هنا كان بيطلع كاستثناء
  /// غير معالج من زرار الـSnackBar.
  Future<void> _undoMute(String authorId, bool muted) async {
    try {
      await widget.repository.setAuthorMuted(authorId, muted);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('التراجع ماحصلش، جرّب تاني')),
      );
      return;
    }
    if (!mounted) return;
    // لو لسه واقفين على نفس الشخص، الحالة المعروضة ترجع زي ما كانت.
    if (_groups.isNotEmpty && _group.author.id == authorId) {
      setState(() => _authorMuted = muted);
    }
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
        // السحب اللي بيتلغي (إيماءة تانية بتكسب، أو المؤشر بيسيب الشاشة)
        // ماكانش بيرجّع `_dragY` لصفر، فالمحتوى بيفضل مرفوع/منزّل ثابت
        // والهيدر يبان مقصوص من فوق.
        onVerticalDragCancel: () {
          if (_dragY != 0) setState(() => _dragY = 0);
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
        // سحب أفقي = «التالي»/«السابق» بنفس ترتيب اللمس على الأطراف.
        // قبل كده كان بينط للشخص اللي بعده على طول، فلو عندك أكتر من حالة
        // السحب كان بيضيّع الباقي (والعارض بيتقفل لو مفيش شخص تاني).
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -250) {
            _next();
          } else if (velocity > 250) {
            _previous();
          }
        },
        child: Transform.translate(
          offset: Offset(0, _dragY),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              _StatusCanvas(
                item: item,
                key: ValueKey<String>(item.id),
                paused: _paused,
                muted: statusVideoMuted(
                  web: kIsWeb,
                  authorMuted: _authorMuted,
                  soundOn: _soundOn,
                ),
                onVideoDuration: (duration) =>
                    _applyVideoDuration(item.id, duration),
                onMediaReady: _onMediaReady,
                videoBuilder: widget.videoBuilder,
              ),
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
                            const SizedBox(
                                height: StatusSceneTokens.progressTopGap),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: Space.u12),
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
                              onNewStatus: _isMine ? _newStatus : null,
                              onMute: _isMine ? null : _toggleMute,
                              onReport: _isMine ? null : _report,
                              muted: _authorMuted,
                              // زرار السماعة: فيديو على الويب بس، ومش لما
                              // المستخدم كاتم صاحب الحالة (الكتم ساعتها مقصود).
                              onToggleSound: kIsWeb &&
                                      item.isVideo &&
                                      !_authorMuted
                                  ? () =>
                                      setState(() => _soundOn = !_soundOn)
                                  : null,
                              soundOn: _soundOn,
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      if (_isMine)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                              Space.u12, Space.u0, Space.u12, Space.u10),
                          child: _ViewersCapsule(
                            repository: widget.repository,
                            statusId: item.id,
                            onTap: _openViewers,
                          ),
                        )
                      else
                        // الشريط السفلي (تفاعل + رد) بيمتص اللمسة: العارض
                        // بيفسّر أي لمسة في يمين/شمال الشاشة كتنقّل، فدوسة
                        // التفاعل كانت بتتقرأ كـ«التالي» كمان والشاشة
                        // بتقفل/تتنقل بعد ما التفاعل يتسجل.
                        GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {},
                          child: Column(
                          children: <Widget>[
                            StatusReactionBar(
                              repository: widget.repository,
                              statusId: item.id,
                              myId: widget.meId,
                            ),
                            ValueListenableBuilder<bool>(
                              valueListenable: NetworkStatus.instance.online,
                              builder: (context, online, _) => _ReplyBar(
                                controller: _reply,
                                focusNode: _replyFocus,
                                authorName: _group.author.displayName,
                                sending: _sendingReply,
                                expanded: _replyExpanded,
                                offline: !online,
                                onExpand: () =>
                                    setState(() => _replyExpanded = true),
                                onSend: _sendReply,
                                tokens: t,
                              ),
                            ),
                          ],
                          ),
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
  const _StatusCanvas({
    super.key,
    required this.item,
    this.paused = false,
    this.muted = false,
    this.onVideoDuration,
    this.onMediaReady,
    this.videoBuilder,
  });

  /// بديل مشغل الفيديو في الاختبارات (شوف `StatusViewerScreen.videoBuilder`).
  final Widget Function(StatusItem item, VoidCallback onReady)? videoBuilder;

  /// أول فريم من الميديا اترسم — العارض بيبدأ المؤقت من هنا.
  final VoidCallback? onMediaReady;

  /// كاتم صاحب الحالة: صوت الفيديو يفضل مقفول.
  final bool muted;

  final StatusItem item;

  /// الحالة موقوفة (ضغط طويل): الفيديو يقف معاها.
  final bool paused;

  /// المدة الحقيقية من المشغل، للفيديو اللي مفيهوش `duration_ms`.
  final ValueChanged<Duration>? onVideoDuration;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);

    if (item.isVideo && (item.mediaPath ?? '').isNotEmpty) {
      final Widget? stub = videoBuilder?.call(item, () => onMediaReady?.call());
      return ColoredBox(
        color: t.viewerCanvas,
        child: stub ??
            StatusVideo(
              path: item.mediaPath!,
              play: !paused,
              muted: muted,
              onDuration: onVideoDuration,
              onReady: onMediaReady,
            ),
      );
    }

    if (item.isImage && (item.mediaPath ?? '').isNotEmpty) {
      return ColoredBox(
        color: t.viewerCanvas,
        // من غير errorWidget مخصص: StatusImage بتعرض رسالة واضحة + إعادة
        // محاولة بدل الشاشة السوداء لو الصورة ما فتحتش.
        child: StatusImage(
          path: item.mediaPath!,
          fit: BoxFit.contain,
          onReady: onMediaReady,
        ),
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
    // النص لازم يفضل مقروء على أي خلفية: الأبيض على الخلفيات الغامقة
    // المعتمدة، و`storyTextOnBright` على أي خلفية فاتحة. الحالات القديمة
    // اتحفظت بخلفيات فاتحة (#FFD166 وغيرها) والأبيض عليها بين 1.4 و2.5:1
    // — يعني نص مش مقروء. الاختيار بالتباين الفعلي مش باللون بس.
    // من الباليت مباشرة مش من StatusTokens: الملف ده لسه فيه الثابت القديم
    // #111B21، وبريست ocean محتاج #0F172A عشان النص يفضل مقروء عليه.
    final ink = _readableInk(
      color,
      statusMatWhite,
      context.colors.storyTextOnBright,
    );
    // نمط المواصفة: displayTitle (26/w700) بارتفاع سطر 1.45. النص الطويل
    // بينزل بمقاسه من statusTextStyleFor عشان ما يتقطعش، والارتفاع ثابت.
    // المواصفة: displayTitle (26/w700) بارتفاع سطر 1.45، بمقاس واحد لكل
    // الحالات. النص الطويل بيتقصّر بـellipsis على سطور محدودة، مش يصغّر:
    // مقاسين خط في نفس القايمة بيخلّوا الشاشة تبان مختلفة من حالة لحالة.
    final style = context.typography.displayTitle.copyWith(height: 1.45);
    final wrapCap = statusWrapCap(context);
    return DecoratedBox(
      decoration: BoxDecoration(gradient: statusBackgroundGradient(color)),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(
              horizontal: StatusSceneTokens.textCardMarginH),
          child: ConstrainedBox(
            // سقف عرض صريح للنص: لو أي أب إدّى عرض غير محدود (Row أو سكرول
            // أفقي)، النص كان بيتقاس بطوله الكامل فيوسّع مساحة سكرول الصفحة
            // على الويب ويزح الـglass pane. والسقف الثاني حد الكارت في
            // المواصفة (560).
            constraints: BoxConstraints(
              maxWidth: wrapCap < StatusSceneTokens.textCardMaxWidth
                  ? wrapCap
                  : StatusSceneTokens.textCardMaxWidth,
            ),
            child: RepaintBoundary(
              // نص الحالة بيتكتب على التدرّج مباشرةً، من غير إطار ولا زوايا
              // مرسومة: واتساب أندرويد ماعندهاش كارت حوالين نص الحالة،
              // والإطار كان بيقفل النص في مستطيل مش موجود في المرجع.
              child: Padding(
                padding: const EdgeInsets.all(
                  StatusSceneTokens.textCardPadding,
                ),
                child: Text(
                    item.displayText,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    maxLines: 10,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    // مقياس التطبيق (AppTextScale) هو المرجع: النص بيتكبر مع
                    // إعداد حجم الخط زي المحادثات بالظبط.
                    textScaler: MediaQuery.textScalerOf(context),
                    style: style.copyWith(
                      color: ink,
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
          ),
        ),
    );
  }
}


/// لون نص الحالة فوق خلفيتها: الأعلى تباينًا بين الأبيض والنص الغامق.
///
/// الخلفيات الثمانية المعتمدة كلها غامقة فبتاخد الأبيض، لكن الحالات
/// القديمة ممكن تكون بخلفية فاتحة، وساعتها الأبيض بيسقط تحت 4.5:1.
Color _readableInk(Color background, Color onDark, Color onBright) {
  final bg = background.computeLuminance();
  double ratio(Color ink) {
    final lum = ink.computeLuminance();
    final hi = lum > bg ? lum : bg;
    final lo = lum > bg ? bg : lum;
    // الثابت ده جزء من معادلة التباين (WCAG)، مش قيمة تصميم.
    return (hi + 0.05) / (lo + 0.05); // design-lint: ok (ثابت معادلة التباين)
  }

  return ratio(onDark) >= ratio(onBright) ? onDark : onBright;
}

class _Scrims extends StatelessWidget {
  const _Scrims();

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return IgnorePointer(
      child: Column(
        children: <Widget>[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  c.mediaScrimSoft,
                  c.mediaScrimSoft.withValues(alpha: 0)
                ],
              ),
            ),
            // المواصفة: شريط التقدم والهيدر فوق ستارة ناعمة بارتفاع u88.
            child: const SizedBox(height: Space.u88, width: double.infinity),
          ),
          const Spacer(),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: <Color>[
                  c.mediaScrimStrong,
                  c.mediaScrimStrong.withValues(alpha: 0)
                ],
              ),
            ),
            child: const SizedBox(height: Space.u140, width: double.infinity),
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
    final c = context.colors;
    return Row(
      children: <Widget>[
        for (var i = 0; i < count; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsetsDirectional.only(
                end: i == count - 1 ? 0 : Space.u4,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(Radii.pill),
                child: SizedBox(
                  height: Sizes.progressBarHeight,
                  child: Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ColoredBox(color: c.onMediaSoft),
                      if (i < index)
                        ColoredBox(color: c.onMedia)
                      else if (i == index)
                        AnimatedBuilder(
                          animation: progress,
                          builder: (context, _) => FractionallySizedBox(
                            // RTL: الشريط بيتلي من اليمين (start) للشمال.
                            alignment: AlignmentDirectional.centerStart,
                            widthFactor: progress.value.clamp(0.0, 1.0),
                            child: ColoredBox(color: c.onMedia),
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
    this.onToggleSound,
    this.soundOn = false,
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

  /// زرار الصوت: null = مش موجود (أندرويد، أو الحالة مش فيديو، أو كتم مقصود).
  final VoidCallback? onToggleSound;
  final bool soundOn;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final typo = context.typography;
    final name = typo.chatTitle.copyWith(color: c.onMedia);
    final time = typo.caption.copyWith(color: c.onMediaDim);

    // ارتفاع أدنى مش ارتفاع ثابت: الوقت ممكن يحتاج سطرين مع تكبير الخط،
    // والهيدر جوه Column فيه Spacer فمفيش مشكلة إنه يطول. الارتفاع الثابت
    // كان بيقص السطر من غير ما الـellipsis يبان.
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.textScalerOf(context)
            .scale(Space.u64)
            .clamp(Space.u64, 140.0),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.u12),
        child: Row(
          children: <Widget>[
            Container(
              width: Sizes.avatarSm,
              height: Sizes.avatarSm,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: c.storyRingUnseen,
                  width: StatusSceneTokens.headerRingWidth,
                ),
              ),
              child: ClipOval(
                child: StatusRing(
                  initial: group.author.initial,
                  seed: group.author.displayName.isEmpty
                      ? group.author.id
                      : group.author.displayName,
                  avatarUrl: group.author.avatarUrl,
                  avatarImage: avatarImage,
                  // نفس مصدر الصورة بتاع باقي التطبيق: حل المسار والافتراضي
                  // الرمادي، بدل دايرة فاضية لو الصورة لسه ما اتحملتش.
                  // (لو فيه صورة جاهزة للقطات، الحلقة بتستخدمها زي الأول.)
                  avatar: avatarImage != null
                      ? null
                      : UserAvatar(
                          name: group.author.displayName.isEmpty
                              ? group.author.id
                              : group.author.displayName,
                          uid: group.author.id,
                          path: group.author.avatarUrl,
                          radius:
                              StatusRing.avatarDiameter(Sizes.avatarSm - 2) / 2,
                        ),
                  style: StatusRingStyle.seen,
                  size: Sizes.avatarSm - 2,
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
                    // العمر والمتبقي في سطر واحد («قبل 3 س · متبقي 21 س»):
                    // الساعة لوحدها مش بتقول للمستخدم الحالة هتخلص امتى.
                    statusTimeLabel(
                      createdAt: item.createdAt,
                      expiresAt: item.expiresAt,
                      now: now,
                    ),
                    // سطرين: «قبل ٣ س · متبقي ١٨ س» بيطول مع تكبير الخط،
                    // وكان بيتقص عند حافة الشاشة من غير نقاط.
                    maxLines: 2,
                    softWrap: true,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.rtl,
                    style: time,
                  ),
                ],
              ),
            ),
            if (onToggleSound != null) ...<Widget>[
              SizedBox(
                width: Sizes.touchTargetMin,
                height: Sizes.touchTargetMin,
                child: IconButton(
                  key: const Key('status-sound-toggle'),
                  tooltip: soundOn ? 'كتم صوت الحالة' : 'تشغيل صوت الحالة',
                  onPressed: onToggleSound,
                  icon: Icon(
                    soundOn
                        ? Icons.volume_up_rounded
                        : Icons.volume_off_rounded,
                    color: context.colors.onMedia,
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
            ],
            if (isMine && onDelete != null) ...<Widget>[
              // مساحة اللمس على التوكن؛ الأيقونة نفسها مش بتكبر.
              SizedBox(
                width: Sizes.touchTargetMin,
                height: Sizes.touchTargetMin,
                child: IconButton(
                  tooltip: 'حذف الحالة',
                  onPressed: onDelete,
                  icon: const Icon(
                    Icons.delete_outline_rounded,
                    color: statusInkFFFFB3B3,
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
              _MoreButton(
                isMine: true,
                onSave: onSave,
                onNewStatus: onNewStatus,
              ),
            ] else
              _MoreButton(
                isMine: false,
                onMute: onMute,
                onReport: onReport,
                muted: muted,
              ),
            SizedBox(
              width: Sizes.touchTargetMin,
              height: Sizes.touchTargetMin,
              child: IconButton(
                tooltip: 'إغلاق',
                onPressed: onClose,
                icon: const Icon(Icons.close_rounded, color: statusMatWhite),
              ),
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
    this.muted = false,
  });

  final bool isMine;
  final VoidCallback? onSave;
  final VoidCallback? onNewStatus;
  final VoidCallback? onMute;
  final VoidCallback? onReport;

  /// حالات صاحب الحالة مكتومة عندي؟ القائمة كانت بتقول «كتم» دايمًا حتى
  /// وهو مكتوم، فالمستخدم يدوس عليها وهو فاكر إنه هيكتم فيلاقي العكس.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final t = statusTokensOf(context);
    // `AppMenuButton` بدل `PopupMenuButton`: القايمة كانت بتفتح على خلفية
    // شفافة فوق الحالة، فبنودها كانت بتتقري مع الصورة وراها.
    return AppMenuButton<String>(
      tooltip: 'المزيد',
      icon: Icons.more_vert_rounded,
      color: statusMatWhite,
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
              leading: const Icon(Icons.download_rounded),
              title: const Text('حفظ على الجهاز'),
            ),
          ),
          PopupMenuItem<String>(
            value: 'new',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.add_circle_outline),
              title: const Text('إضافة حالة جديدة'),
            ),
          ),
        ] else ...<PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'mute',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                muted ? Icons.volume_up_rounded : Icons.volume_off_rounded,
              ),
              title: Text(
                muted ? 'إلغاء كتم حالات صاحب الحالة' : 'كتم حالات صاحب الحالة',
              ),
            ),
          ),
          PopupMenuItem<String>(
            value: 'report',
            child: ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.flag_outlined, color: t.dangerAccent),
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

  /// القراءة فشلت (شبكة) — مختلف عن «صفر مشاهدين»: الأول «مش عارف»،
  /// والتاني «محدش شاف». الخلط بينهم كان بيقول لصاحب الحالة إن حالته
  /// محدش شافها وهو أصلًا مش عارف.
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_ViewersCapsule oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.statusId == widget.statusId) return;
    // الكبسولة بتفضل في نفس مكانها في الشجرة لما العارض ينتقل لحالة تانية،
    // فالـState بيتعاد استخدامه و`initState` ما بتتنادش تاني: العدد كان
    // بيفضل عدد الحالة اللي فتحنا عليها.
    _count = null;
    _load();
  }

  Future<void> _load() async {
    try {
      final int count = await widget.repository.viewerCount(widget.statusId);
      if (mounted) {
        setState(() {
          _count = count;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _count;
    final label = _failed ? 'مش قادر أجيب المشاهدين' : statusViewersLabel(count);
    return Center(
      child: GestureDetector(
        onTap: _failed ? () => unawaited(_load()) : widget.onTap,
        child: Container(
          height: Sizes.touchTargetMin,
          constraints: const BoxConstraints(minWidth: 140),
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          decoration: BoxDecoration(
            color: context.colors.mediaScrimSoft,
            borderRadius: BorderRadius.circular(Radii.r24),
            border: Border.all(color: context.colors.onMediaBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                Icons.keyboard_arrow_up_rounded,
                size: 18,
                color: statusMatWhite,
              ),
              const Icon(
                Icons.visibility_outlined,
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
    required this.offline,
    required this.onExpand,
    required this.onSend,
    required this.tokens,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String authorName;
  final bool sending;
  final bool expanded;

  /// مفيش نت: المواصفة بتوقف الرد السريع وتنبّه بدل ما تخلّي المستخدم يبعت
  /// رد ما بيوصلش.
  final bool offline;
  final VoidCallback onExpand;
  final Future<void> Function([String? quick]) onSend;
  final StatusTokens tokens;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final typo = context.typography;

    return Padding(
      padding:
          const EdgeInsets.fromLTRB(Space.u12, Space.u0, Space.u12, Space.u10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (offline)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.u8),
              child: Text(
                'مفيش اتصال — هتقدر ترد أول ما الشبكة ترجع',
                textAlign: TextAlign.center,
                style: typo.meta.copyWith(color: c.warning),
              ),
            ),
          // **صف إيموجي واحد بس في الشاشة**، وهو بتاع التفاعل
          // (`StatusReactionBar` فوق حقل الرد). كان فيه صف تاني هنا بيظهر
          // لما الحقل يتفوّس، ودوسة الإيموجي فيه كانت **بتبعت رسالة شات**
          // (`onSend(emoji)`) بدل ما تسجّل تفاعل — يعني نفس الإيموجي بيعمل
          // حاجتين مختلفين حسب هو في أنهي صف. واتساب: الإيموجي على الحالة
          // تفاعل دايمًا.
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: Container(
                  // السقف نسبة من ارتفاع الشاشة مش رقم مثبت: مع تكبير الخط
                  // الحقل بيكبر، ولو زاد عن السقف بيسكرول من جوه.
                  constraints: BoxConstraints(
                    minHeight: Sizes.touchTargetMin,
                    maxHeight: (MediaQuery.sizeOf(context).height * 0.4)
                        .clamp(Sizes.touchTargetMin, 320.0),
                  ),
                  padding: const EdgeInsets.symmetric(
                      horizontal: Space.u16, vertical: Space.u10),
                  decoration: BoxDecoration(
                    // المواصفة: كبسولة r24 على mediaScrimStrong بحد ذهبي.
                    color: c.mediaScrimStrong,
                    borderRadius: BorderRadius.circular(Radii.r24),
                    border: Border.all(
                      color: c.accentGoldBorder,
                      width: Sizes.borderWidth,
                    ),
                  ),
                  child: TextField(
                    controller: controller,
                    focusNode: focusNode,
                    enabled: !offline,
                    onTap: onExpand,
                    minLines: 1,
                    maxLines: 3,
                    style: typo.body.copyWith(color: c.onMedia),
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => onSend(),
                    // النص الإرشادي على سطر واحد بـellipsis: مع تكبير الخط
                    // 2.0 على شاشة 320 كان بيلف سطرين ويقصّر الحقل.
                    decoration: InputDecoration(
                      isDense: true,
                      // كل الحدود صفر: الكبسولة اللي حوالين الحقل هي الحد
                      // الوحيد، وأي حد من الثيم كان بيرسم مستطيل جواها.
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      disabledBorder: InputBorder.none,
                      contentPadding: EdgeInsets.zero,
                      hintText: 'رد على حالة $authorName…',
                      hintMaxLines: 1,
                      hintStyle: typo.body.copyWith(color: c.onMediaDim),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.u8),
              Semantics(
                button: true,
                label: 'إرسال',
                child: GestureDetector(
                  onTap: sending || offline ? null : () => onSend(),
                  child: Container(
                    width: Sizes.touchTargetMin,
                    height: Sizes.touchTargetMin,
                    decoration: BoxDecoration(
                      color: offline ? c.onMediaSoft : c.accentGold,
                      shape: BoxShape.circle,
                    ),
                    child: sending
                        ? Padding(
                            padding: const EdgeInsets.all(Space.u14),
                            child: CircularProgressIndicator(
                              strokeWidth: Sizes.borderWidth,
                              color: c.onAccentGold,
                            ),
                          )
                        : Icon(
                            Icons.send_rounded,
                            size: Sizes.iconMd,
                            color: offline ? c.onMediaDim : c.onAccentGold,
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
