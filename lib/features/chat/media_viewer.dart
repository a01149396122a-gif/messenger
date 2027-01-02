import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, PointerDownEvent, PointerMoveEvent, PointerEvent;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:video_player/video_player.dart';

import '../../config/features.dart';
import '../../data/media_cache.dart';
import '../../data/media_service.dart';
import '../../domain/models/message.dart';
import '../../theme/app_theme.dart';
import 'media_file_name.dart';
import '../../theme/tokens.dart';
import 'media_io_stub.dart'
    if (dart.library.js_interop) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import '../../design/numerals.dart';
import 'sticker_editor_screen.dart';
import 'share_service.dart';
import '../../design/widgets/app_menu.dart';
import '../../core/timeouts.dart';

/// أقصى عرض لفك ترميز الصورة في العارض (التكبير محتاج أكتر من المعاينة).
const int viewerDecodeWidth = 4096;

/// امتدادات الفيديو اللي العارض بيعرضها بمشغّل بدل صورة.
const Set<String> viewerVideoExtensions = <String>{
  'mp4', 'm4v', 'mov', 'webm', 'mkv', '3gp', 'avi',
};

/// العنصر فيديو؟ الرسالة بتقول `isVideo`، ولو مفيش رسالة (معاينة قبل
/// الإرسال مثلًا) بنحكم من امتداد المسار.
bool isVideoItem(MediaViewerItem item) {
  final ChatMessage? message = item.message;
  if (message != null) return message.isVideo;
  final String path = item.path;
  final int dot = path.lastIndexOf('.');
  if (dot < 0 || dot == path.length - 1) return false;
  return viewerVideoExtensions.contains(path.substring(dot + 1).toLowerCase());
}

/// عنصر واحد في العارض.
class MediaViewerItem {
  const MediaViewerItem({
    required this.path,
    this.thumbPath,
    this.senderName = '',
    this.width,
    this.height,
    this.message,
  });

  final String path;

  /// مسار النسخة المصغّرة (نفس الباكت). لو موجودة بتتعرض فورًا والصورة
  /// الكاملة بتيجي بعدها، بدل سبينر على الشاشة لحد ما ٢–٣ ميجا توصل.
  final String? thumbPath;
  final String senderName;
  final double? width;
  final double? height;

  /// الرسالة اللي الصورة جزء منها.
  ///
  /// العارض بيعرض مسار ملف بس، فمن غير مرجع الرسالة ميقدرش يعمل عليها
  /// أي فعل (نجمة/تحويل/حذف): مش عارف هي أنهي رسالة. مرجع اختياري —
  /// الشاشات اللي بتفتح العارض على ملف مش رسالة (زي معاينة قبل الإرسال)
  /// بتسيبه فاضي.
  final ChatMessage? message;
}

/// عارض الصور: تمرير بين صور المحادثة، تكبير بإصبعين، ودبل تاب 1↔2.5.
///
/// الشريط العلوي فيه اسم المرسل والعداد «2 من 5»، والشريط السفلي فيه
/// «حفظ على الجهاز» و«مشاركة». الصورة الصغيرة بتتقري في النص من غير
/// تكبير (مش بتتمدد لتملأ الشاشة).
/// أقل عرض بيسيب مساحة لقرص «رد» نصّي في الشريط السفلي. تحته «رد» بيبقى
/// أيقونة، وإلا القرص بياكل الشريط ويبان كأنه خانة كتابة.
const double _narrowViewerWidth = 360;

class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.initialVideoPosition,
    this.resolveUrl,
    this.resolveFile,
    this.onSave,
    this.onShare,
    this.onStar,
    this.onForward,
    this.onDelete,
    this.chatTitle = '',
    this.onEdit,
    this.onViewInChat,
    this.onReact,
    this.onReply,
    this.isStarred,
  });

  final List<MediaViewerItem> items;
  final int initialIndex;

  /// موضع البداية للفيديو: الشات بيفتح الفيديو من نفس الثانية اللي وقف
  /// عندها في الفقاعة، مش من الأول.
  final Duration? initialVideoPosition;

  /// على الويب مفيش ملف على القرص: بنجيب لينك موقّع وقت الحاجة.
  final Future<String?> Function(String path)? resolveUrl;

  /// على الموبايل `path` ده مسار التخزين جوه الباكت، مش ملف على الجهاز.
  /// الدالة دي بتحوّله لملف محلي (من الكاش أو بتنزّله) قبل العرض والحفظ
  /// والمشاركة. قبل كده العارض كان بيفتح `File(path)` على المسار الخام
  /// فالصورة ماكانتش بتظهر أصلًا على أندرويد، والحفظ/المشاركة بياخدوا
  /// مسار مش موجود.
  final Future<File?> Function(String path)? resolveFile;

  /// خطّافات للاختبارات: بديل الحفظ/المشاركة من غير قناة النظام.
  final Future<bool> Function(File file, String fileName)? onSave;
  final Future<bool> Function(File file, String fileName)? onShare;

  // أفعال الرسالة اللي العارض بيعرضها — الأرضية لأزرار واتساب في العارض.
  //
  // كل واحد بياخد الرسالة نفسها (من [MediaViewerItem.message]) وبيرجّع
  // صح/غلط: true يعني الحالة اتغيّرت ونجمعة العارض تتحدّث. الشات هو اللي
  // بيمرّرها، والعارض بيرسم البند بس لما الكول-باك موجود — فمفيش بند
  // بيفتح على الفاضي.
  final Future<bool> Function(ChatMessage message)? onStar;
  final Future<bool> Function(ChatMessage message)? onForward;
  final Future<bool> Function(ChatMessage message)? onDelete;

  /// عنوان المحادثة — السطر التاني في الشريط العلوي، زي واتساب: اسم
  /// المرسل فوق واسم المحادثة تحته.
  final String chatTitle;

  /// «تعديل» في قائمة ⋮. لو null العنصر ما بيظهرش خالص: مفيش مسار حقيقي
  /// في التطبيق يعدّل الرسالة من العارض لحد ما الشات يوصّله.
  final Future<bool> Function(ChatMessage message)? onEdit;

  /// «عرض في الدردشة» في القائمة — بيرجّع true لما الشات يلاقي الرسالة.
  final Future<bool> Function(ChatMessage message)? onViewInChat;

  /// تفاعل سريع من شريط التفاعل تحت العارض (👍/❤️ أو من المنتقي).
  final Future<bool> Function(ChatMessage message, String emoji)? onReact;

  /// «رد»: الشات هو اللي بيمسك حقل الرد، فالعارض بيسلّمه الرسالة.
  final void Function(ChatMessage message)? onReply;

  /// هل الرسالة مميّزة بنجمة دلوقتي؟ النجمة حالة في الريبو مش حقل في
  /// الرسالة، فالعارض بيرسم النجمة مالية ولا فاضية على أساس الدالة دي.
  final bool Function(ChatMessage message)? isStarred;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

/// صف ٣١: مقدار التصغير عند العتبة (1.0 → 0.85) وقد إيه المحتوى يبهت،
/// وسرعة الرمية اللي بتقفل من غير ما توصل العتبة.
const double _kDragScaleDrop = 0.15;
const double _kCanvasFade = 0.9;
const double _dismissFling = 700;

/// أفعال قائمة ⋮ في العارض.
enum _ViewerAction {
  edit,
  share,
  forward,
  star,
  viewInChat,
  createSticker,
  openInNewTab,
  delete,
}

class _MediaViewerState extends State<MediaViewer>
    with TickerProviderStateMixin {
  // أي index برّه المدى بيتقص: PageController بـinitialPage أكبر من
  // عدد الصور بيدي شاشة سودة، والعداد كان بيطلع «9 / 8».
  // بدون صور مفيش مدى نلفّه عليه: clamp(0, -1) بيرمي ArgumentError، وكان
  // بيوقع في dispose لما العارض يفتح على قايمة فاضية.
  late final int _start = widget.items.isEmpty
      ? 0
      : widget.initialIndex.clamp(0, widget.items.length - 1);
  late final PageController _pages = PageController(initialPage: _start);
  late int _index = _start;

  /// معامل التكبير الحالي لكل صفحة — الدبل تاب بيبدّل بين 1 و2.5.
  final Map<int, TransformationController> _zoom =
      <int, TransformationController>{};
  late final AnimationController _zoomAnim = AnimationController(
    vsync: this,
    duration: AppMotion.base.normal,
  );

  /// التكبير الحالي: الحاوية والـtween بيتغيّروا مع كل ضغطة، والمستمع
  /// واحد ثابت — قبل كده كان بيتضاف كلوزر جديد كل مرة من غير ما يتشال.
  Matrix4Tween? _zoomTween;
  TransformationController? _zoomController;

  void _onZoomTick() {
    final tween = _zoomTween;
    final controller = _zoomController;
    if (tween == null || controller == null) return;
    controller.value = tween.transform(
      context.motion.standardCurve.transform(_zoomAnim.value),
    );
  }
  final Map<int, String?> _urls = <int, String?>{};

  /// لينك المصغّرة لكل index (ويب بس) — بيتحلّ قبل لينك الأصل عشان
  /// تظهر بسرعة.
  final Map<int, String?> _thumbUrls = <int, String?>{};

  /// لينكات وصلت ولسه ما اتنشرتش.
  ///
  /// `resolveUrl` بيرجع لكل عنصر لوحده، فمعرض فيه ٤٠ صورة كان بيعمل ٤٠
  /// setState (وضعفهم مع المصغرات) في نفس اللحظة، وكل واحدة بتعيد بناء
  /// العارض كله. الردود بتتجمع هنا وتتنشر بـ setState واحدة في آخر الفريم.
  final Map<int, String?> _pendingUrls = <int, String?>{};
  final Map<int, String?> _pendingThumbUrls = <int, String?>{};
  bool _publishScheduled = false;

  /// ملفات الصور على الجهاز: مسار التخزين ← الملف. بيتحسب مرة لكل مسار،
  /// فالتقليب بين الصور مش بيعمل تنزيل تاني.
  final Map<String, Future<File?>> _files = <String, Future<File?>>{};

  Future<File?> _fileFor(String path) => _files.putIfAbsent(
        path,
        () => (widget.resolveFile ?? _cachedFile)(path),
      );

  /// ملف العنصر للحفظ/المشاركة. الفيديو بيتجاب بالبث (ملف على القرص) مش
  /// كبايتات في الرام، ولو البث ما نفعش بنرجع للطريق القديم.
  Future<File?> _fileForSave(MediaViewerItem item) async {
    if ((item.message?.isVideo ?? false) && kStreamViewerVideo) {
      final streamed = await MediaCache.instance.getStreamed(item.path);
      if (streamed != null) return streamed;
    }
    return _fileFor(item.path);
  }

  /// دوران الصورة الحالية: ربع لفة لكل ضغطة على «تدوير» (٠..٣).
  final Map<int, int> _turns = <int, int>{};

  /// النجمة المحلية لكل رسالة — بتتحدّث بعد ما الريبو يقول إن التغيير تم.
  final Map<String, bool> _starred = <String, bool>{};

  /// التفاعل المختار لكل رسالة (إيموجي واحد زي واتساب).
  final Map<String, String> _reactions = <String, String>{};

  /// المسارات اللي بتتحمّل دلوقتي: مكان أيقونة التحميل بيبان سبينر.
  final Set<String> _saving = <String>{};

  /// منتقي الإيموجي في شريط التفاعل مفتوح.
  bool _pickerOpen = false;

  /// الإيموجي السريعة في شريط التفاعل، واللي في المنتقي (نفس ترتيب
  /// واتساب في الفيديو المرجعي).
  static const List<String> _quickEmojis = <String>['👍', '❤️'];
  static const List<String> _pickerEmojis = <String>[
    '😀', '😂', '😭', '😮', '😍', '❤️', '👍',
  ];

  static Future<File?> _cachedFile(String path) =>
      MediaCache.instance.get(path);

  /// السحب الرأسي لإغلاق العارض (صف ٣١): الإزاحة الحالية وحدّ الإغلاق.
  /// تتبع الإصبع لحظي (مفيش أنيميشن أثناء السحب)، والأنيميشن بس في
  /// الرجوع (normal = 200ms) أو الإغلاق (fast = 120ms).
  double _dragY = 0;
  static const double _dismissThreshold = Space.u120;
  late final AnimationController _dragAnim = AnimationController(vsync: this);
  double _animFrom = 0;
  double _animTo = 0;
  /// أي index برّه المدى بيتقص عند القراءة كمان، مش عند التعيين بس:
  /// العارض بيتبني تاني لو قايمة الصور اتغيّرت (صور بتتشال/بتتحمّل)،
  /// وساعتها `_index` القديم ممكن يبقى أكبر من الطول الجديد والعدّاد
  /// يطلع «9 / 5».
  int get _safeIndex {
    final n = widget.items.length;
    if (n <= 0) return 0;
    return _index.clamp(0, n - 1);
  }

  MediaViewerItem get _current => widget.items[_safeIndex];

  /// الرسالة اللي العارض واقف عليها (null لو العنصر مش رسالة، زي معاينة
  /// قبل الإرسال). أزرار النجمة/التحويل/الحذف بتقرا منها.
  ChatMessage? get _currentMessage => _current.message;

  /// بتنده على الكول-باك المناسب للرسالة الحالية، وبترجّع false لو
  /// مفيش كول-باك أو مفيش رسالة (الزر يبقى معطّل في الحالة دي).
  ///
  /// دي نقطة الدخول الوحيدة لأزرار الرسالة في العارض (نجمة/تحويل/حذف):
  /// الأزرار لسه مش مركّبة، وأول ما تتركب بتنادي
  /// `runMessageAction(widget.onStar)` وهكذا — مفيش منطق جديد يتكتب.
  /// عامة (مش خاصة) عشان تكون الـAPI بتاعت الشاشة مش دالة داخلية ميتة.
  Future<bool> runMessageAction(
    Future<bool> Function(ChatMessage message)? handler,
  ) async {
    final ChatMessage? message = _currentMessage;
    if (message == null || handler == null) return false;
    final bool changed = await handler(message);
    if (changed && mounted) setState(() {});
    return changed;
  }

  /// الاتجاه: في RTL أول صورة على اليمين، فالتقدّم لقدام = شمال.
  bool get _rtl => Directionality.of(context) == TextDirection.rtl;

  /// التنقّل بين الصور بالسهم أو بالزرار على الشاشة.
  ///
  /// كان الـPageView بيسحب باللمس بس: على الديسكتوب `dragDevices` الافتراضي
  /// مافيهوش الماوس، فما كانش ينفع تقلّب صورة غير على الموبايل. دلوقتي
  /// الماوس والتراكباد بيسحبوا زي اللمس، والسهمين بيمشوا نفس المسار.
  void _goTo(int index) {
    final n = widget.items.length;
    if (n <= 1 || !_pages.hasClients) return;
    final target = index.clamp(0, n - 1);
    if (target == _safeIndex) return;
    _pages.animateToPage(
      target,
      duration: context.motion.normal,
      curve: context.motion.standardCurve,
    );
  }

  void _next() => _goTo(_safeIndex + 1);
  void _previous() => _goTo(_safeIndex - 1);

  @override
  void initState() {
    super.initState();
    _dragAnim.addListener(_onDragTick);
    _zoomAnim.addListener(_onZoomTick);
    // المصغّرة الأول: طلبها بيسبق طلب الأصل بنفس اللحظة.
    _warmThumbUrls();
    _warmUrls();
  }

  @override
  void didUpdateWidget(MediaViewer oldWidget) {
    super.didUpdateWidget(oldWidget);
    final n = widget.items.length;
    if (n > 0 && _index > n - 1) _index = n - 1;
    // اللستة اتغيّرت: اللينكات والتدوير والتكبير والنجمة كلها مربوطة
    // بالاندكس، فبقت بتشاور على عناصر تانية. القص لوحده كان بيسيب الحالة
    // دي على العنصر الغلط.
    if (n != oldWidget.items.length) {
      _urls.clear();
      _turns.clear();
      _starred.clear();
      for (final controller in _zoom.values) {
        controller.dispose();
      }
      _zoom.clear();
    }
  }

  /// تقدّم السحب من 0 لـ1 عند العتبة: عليه بيتحسب التصغير والشفافية.
  double get _dragProgress => (_dragY.abs() / _dismissThreshold).clamp(0.0, 1.0);

  void _onDragTick() {
    if (!mounted) return;
    setState(() => _dragY = _animFrom + (_animTo - _animFrom) * _dragAnim.value);
  }

  /// سايب الصباع: تحت العتبة نرجع مكاننا في 200ms، وفوقها نقفل في 120ms.
  void _settleDrag({required bool close}) {
    _animFrom = _dragY;
    _animTo = close
        ? MediaQuery.sizeOf(context).height * (_dragY < 0 ? -1 : 1)
        : 0;
    _dragAnim.duration = close ? context.motion.fast : context.motion.normal;
    _dragAnim.forward(from: 0).whenComplete(() {
      if (!mounted) return;
      if (close) {
        Navigator.of(context).maybePop();
      } else {
        setState(() => _dragY = 0);
      }
    });
  }

  @override
  void dispose() {
    for (final Timer t in _waitTimers.values) {
      t.cancel();
    }
    _waitTimers.clear();
    _dragAnim.dispose();
    for (final c in _zoom.values) {
      c.dispose();
    }
    _zoomAnim.removeListener(_onZoomTick);
    _zoomAnim.dispose();
    _pages.dispose();
    super.dispose();
  }

  TransformationController _controllerFor(int index) =>
      _zoom.putIfAbsent(index, () => TransformationController());

  /// عدد الصفحات اللي بنجهّز لينكها حوالين الصفحة الحالية.
  ///
  /// **ليه نافذة مش المعرض كله؟** قبل كده [_warmThumbUrls] و[_warmUrls]
  /// كانوا بيلفّوا على كل عناصر المعرض وبيطلبوا لينك موقّع لكل واحد مرة
  /// واحدة. معرض فيه ٢٠٠٠ صورة = ٢٠٠٠ طلب شبكة للأصل + ٢٠٠٠ للمصغّرات في
  /// أول ثانية، كلهم على نفس الـ`resolveUrl` — واللينك الموقّع ليه صلاحية
  /// قصيرة، فمعظم اللي بيتجاب في الأول بيبقى منتهي وقت ما المستخدم يوصل
  /// له. النافذة بتخلي تكلفة الفتح ثابتة (٧ عناصر)، والباقي بيتحلّ لما
  /// المستخدم يقرّب منه.
  static const int _warmRadius = 3;

  /// مدى الصفحات اللي بنجهّزها دلوقتي (حوالين [index]).
  ({int from, int to}) _warmWindow(int index) {
    final int n = widget.items.length;
    if (n == 0) return (from: 0, to: -1);
    final int at = index.clamp(0, n - 1);
    return (
      from: (at - _warmRadius).clamp(0, n - 1),
      to: (at + _warmRadius).clamp(0, n - 1),
    );
  }

  void _warmThumbUrls() {
    if (!kIsWeb || widget.resolveUrl == null) return;
    final w = _warmWindow(_safeIndex);
    for (var i = w.from; i <= w.to; i++) {
      if (_thumbUrls.containsKey(i)) continue;
      final thumb = widget.items[i].thumbPath;
      if (thumb == null || thumb.isEmpty) continue;
      unawaited(widget.resolveUrl!(thumb).then((url) {
        _queueResolvedUrl(i, url, thumb: true);
      }));
    }
  }

  void _warmUrls() {
    if (!kIsWeb || widget.resolveUrl == null) return;
    final w = _warmWindow(_safeIndex);
    for (var i = w.from; i <= w.to; i++) {
      if (_urls.containsKey(i)) continue;
      final path = widget.items[i].path;
      // الاندكس اللي طلبناه هو اللي بنقارن بيه بعد الرد: `_safeIndex` وقت
      // الرد بيبقى ممكن يكون اتغيّر بالسحب، فالعنصر اللي المستخدم واقف
      // عليه ما كانش بيتجهّز.
      final int requested = i;
      unawaited(widget.resolveUrl!(path).then((url) {
        _queueResolvedUrl(requested, url, thumb: false);
        // العنصر اللي المستخدم واقف عليه: بنجهّز بايتاته للمشاركة، عشان
        // الضغط على «مشاركة» يبقى جوه نافذة اللمسة.
        if (requested == _safeIndex) {
          unawaited(media_io.prefetchShareBytes(url));
        }
      }));
    }
  }

  /// بتنشر كل اللينكات اللي وصلت من آخر فريم في setState واحدة.
  ///
  /// النشر مجدول لفريم واحد مش لكل رد: الردود بترجع مع بعض، فكلها بتلاقي
  /// النشر متجدول وتستنى معاه، والفريم اللي بعده بيرسمها كلها مرة واحدة.
  void _queueResolvedUrl(int index, String? url, {required bool thumb}) {
    if (!mounted) return;
    (thumb ? _pendingThumbUrls : _pendingUrls)[index] = url;
    if (_publishScheduled) return;
    _publishScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _publishScheduled = false;
      if (!mounted) return;
      if (_pendingUrls.isEmpty && _pendingThumbUrls.isEmpty) return;
      setState(() {
        _urls.addAll(_pendingUrls);
        _thumbUrls.addAll(_pendingThumbUrls);
        _pendingUrls.clear();
        _pendingThumbUrls.clear();
      });
    });
    // مفيش فريم جاي؟ بنطلب واحد، وإلا النشر يفضل مستني لحد أول تفاعل.
    WidgetsBinding.instance.scheduleFrame();
  }

  /// آخر ضغطة لكل صفحة — لتحديد الدبل تاب.
  final Map<int, ({DateTime at, Offset at_})> _lastTap =
      <int, ({DateTime at, Offset at_})>{};

  // ------------------------------------------------------------- pinch يدوي
  //
  // **المشكلة اللي كانت بتخلي التكبير بالإصبعين ميّت خالص:** الـ
  // `InteractiveViewer` في العارض ده متقفّل عند scale ١ (`scaleEnabled:
  // zoomed`)، عشان مايفوزش على الـPageView في الـgesture arena ويكسّر
  // التقليب بالسحب. بس `zoomed` نفسها بتتحسب من الـscale — فإحنا بنطلب
  // «كبر عشان تقدر تكبّر»: قفل كامل، والعربية الوحيدة اللي كانت بتكبّر
  // هي الدبل تاب.
  //
  // الحل: الـ`Listener` تحت شايف **كل** الـpointers ومش بينافس في الـarena
  // أصلًا، فبنبدأ الـpinch منه. أول ما الـscale يعدّي ١٫٠١ الـ
  // `InteractiveViewer` بيتفتح لوحده ويكمّل هو (سحب وتكبير دقيق).
  final Map<int, Offset> _pinch = <int, Offset>{};
  double _pinchBaseDistance = 0;
  double _pinchBaseScale = 1;
  int _pinchPage = 0;

  void _onPointerDownRaw(int index, PointerDownEvent event) {
    _pinch[event.pointer] = event.localPosition;
    if (_pinch.length < 2) return;
    // إصبعين = pinch، مش دبل تاب. من غير السطر ده ضغطة تانية قريبة كانت
    // بتتحسب دبل تاب وتقلب التكبير.
    _lastTap.remove(index);
    _pinchPage = index;
    _pinchBaseDistance = _pinchDistance();
    _pinchBaseScale = _controllerFor(index).value.getMaxScaleOnAxis();
  }

  void _onPointerMoveRaw(PointerMoveEvent event) {
    if (!_pinch.containsKey(event.pointer)) return;
    _pinch[event.pointer] = event.localPosition;
    if (_pinch.length < 2 || _pinchBaseDistance <= 0) return;
    final double ratio = _pinchDistance() / _pinchBaseDistance;
    final double target = (_pinchBaseScale * ratio).clamp(1.0, 4.0);
    final TransformationController controller = _controllerFor(_pinchPage);
    if ((controller.value.getMaxScaleOnAxis() - target).abs() < 0.001) return;
    // بنكبّر حوالين نص المسافة بين الصوابع — ده اللي المستخدم بيقيسه بعينه،
    // مش حوالين ركن الصورة.
    final Offset focal = _pinchFocal();
    controller.value = Matrix4.identity()
      ..translate(focal.dx, focal.dy)
      ..scale(target)
      ..translate(-focal.dx, -focal.dy);
  }

  void _onPointerEndRaw(PointerEvent event) {
    _pinch.remove(event.pointer);
    if (_pinch.length < 2) _pinchBaseDistance = 0;
  }

  double _pinchDistance() {
    if (_pinch.length < 2) return 0;
    final List<Offset> pts = _pinch.values.take(2).toList();
    return (pts[0] - pts[1]).distance;
  }

  Offset _pinchFocal() {
    final List<Offset> pts = _pinch.values.take(2).toList();
    if (pts.length < 2) return Offset.zero;
    return (pts[0] + pts[1]) / 2;
  }

  void _onPointerDown(int index, Offset position, MediaQueryData media) {
    final now = DateTime.now();
    final last = _lastTap[index];
    _lastTap[index] = (at: now, at_: position);
    if (last == null) return;
    final quick = now.difference(last.at) <
        const Duration(milliseconds: 300); // design-lint: ok (مؤقت أو مهلة، مش حركة)
    final near = (position - last.at_).distance < 40;
    if (!quick || !near) return;
    _lastTap.remove(index);
    _toggleZoom(
      index,
      position - Offset(media.size.width / 2, media.size.height / 2),
    );
  }

  /// دبل تاب: 1 ↔ 2.5 في مكان الضغط.
  void _toggleZoom(int index, Offset focal) {
    final controller = _controllerFor(index);
    final current = controller.value.getMaxScaleOnAxis();
    final target = current > 1.2 ? 1.0 : 2.5;
    final begin = controller.value;
    final end = target == 1.0
        ? Matrix4.identity()
        : (Matrix4.identity()
          ..translate(focal.dx * -1.5, focal.dy * -1.5)
          ..scale(2.5));
    _zoomTween = Matrix4Tween(begin: begin, end: end);
    _zoomController = controller;
    _zoomAnim.forward(from: 0);
  }

  /// «فتح في تاب جديد» من قائمة ⋮ (الويب بس).
  Future<void> _openInNewTab() async {
    final int index = _safeIndex;
    var url = _urls[index];
    final item = _current;
    if ((url == null || url.isEmpty) && widget.resolveUrl != null) {
      url = await widget.resolveUrl!(item.path);
      if (mounted && url != null) setState(() => _urls[index] = url);
    }
    if (url == null || url.isEmpty) {
      if (mounted) _toast('اللينك لسه مش جاهز — جرّب تاني');
      return;
    }
    final opened = await media_io.openMediaInNewTab(url);
    if (mounted && !opened) _toast('المتصفح منع فتح تاب جديد');
  }

  /// بتحفظ/تنزّل العنصر الحالي وترجّع النتيجة.
  ///
  /// الرسالة الناجحة جزء من العملية: قبل كده الضغط على أيقونة التحميل كان
  /// بيدّي سبينر وبعده سكوت تام — المستخدم ما بيعرفش إذا الملف اتحفظ ولا
  /// لأ، فيدوس تاني ويعمل نسخ مكررة.
  Future<bool> _save() async {
    // الاندكس قبل أي await: المستخدم ممكن يسحب لعنصر تاني وهو بيتحمّل،
    // ولينك العنصر ده كان بيتكتب مكان القديم (والصورة الغلط بتتحفظ).
    final int index = _safeIndex;
    final item = _current;
    final fileName = _fileNameFor(item.path);
    if (kIsWeb) {
      var url = _urls[index];
      if ((url == null || url.isEmpty) && widget.resolveUrl != null) {
        // ممكن اللينك الموقّع ما يكونش اتحلّ لسه — بنجيبه قبل الحفظ.
        url = await widget.resolveUrl!(item.path);
        if (mounted && url != null) setState(() => _urls[index] = url);
      }
      final ok = await media_io.saveMediaToDevice(
        url: url,
        filePath: null,
        fileName: fileName,
      );
      if (!mounted) return ok;
      if (!ok) {
        // المسار البديل: نفتحها في تاب جديد بدل توست بيقول «افتحها في
        // تاب جديد» ومفيش في الواجهة حاجة اسمها كده.
        final opened = url != null && url.isNotEmpty
            ? await media_io.openMediaInNewTab(url)
            : false;
        if (!mounted) return opened;
        if (opened) {
          _toast('اتفتحت في تاب جديد — احفظها من هناك');
          return true;
        }
        _toast('مش قادر أنزّل الصورة — جرّب من تاب جديد أو شبكة تانية');
        return false;
      }
      _toast('بدأ تنزيل $fileName');
      return true;
    }
    final file = await _fileForSave(item);
    if (!mounted) return false;
    if (file == null) {
      _toast('مش قادر أجهّز الصورة — اتأكد إنها اتحمّلت وجرّب تاني');
      return false;
    }
    final handler = widget.onSave;
    final ok = handler != null
        ? await handler(file, fileName)
        : await media_io.saveMediaToDevice(
            url: null,
            filePath: file.path,
            fileName: fileName,
          );
    if (!mounted) return ok;
    if (!ok) {
      _toast('مش قادر أحفظ الصورة في المعرض');
      return false;
    }
    _toast('اتحفظ في المعرض: $fileName');
    return true;
  }

  /// منفذ المشاركة الوحيد (بيقرر إمتى تتاح المشاركة وإمتى تتاح نسخة
  /// اللينك الصريحة بدلها).
  late final ShareService _shareService = ShareService(
    share: media_io.shareMedia,
    shareTextHandler: media_io.shareText,
  );

  Future<void> _share() async {
    // نفس السبب: اللينك بتاع العنصر اللي اتداس عليه، مش بتاع اللي بقى
    // تحت الإصبع بعد السحب.
    final int index = _safeIndex;
    final item = _current;
    final fileName = _fileNameFor(item.path);
    if (kIsWeb) {
      final url = _urls[index];
      final outcome = await _shareService.shareFile(url: url, fileName: fileName);
      if (!mounted) return;
      if (outcome == ShareOutcome.shared || outcome == ShareOutcome.cancelled) {
        return;
      }
      // مفيش مشاركة لينك صامتة: المستخدم بيقرر — ينسخ اللينك (عارف إنه
      // لينك) أو ينزّل الملف من زرار التنزيل.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(shareUnsupportedMessage),
          action: SnackBarAction(
            label: 'انسخ الرابط',
            onPressed: () {
              unawaited(_shareService.copyLink(url ?? ''));
            },
          ),
        ),
      );
      return;
    }
    final file = await _fileForSave(item);
    if (!mounted) return;
    if (file == null) {
      _toast('مش قادر أجهّز الصورة — اتأكد إنها اتحمّلت وجرّب تاني');
      return;
    }
    final handler = widget.onShare;
    final ok = handler != null
        ? await handler(file, fileName)
        : await media_io.shareMedia(
            url: null,
            filePath: file.path,
            fileName: fileName,
          );
    if (!mounted || ok) return;
    _toast('مش قادر أشارك الصورة');
  }

  /// اسم الملف اللي بيتعرض في شيت المشاركة وفي التنزيل (شوف
  /// [mediaFileNameFor]).
  String _fileNameFor(String path) => mediaFileNameFor(
        path: path,
        attachmentName: _currentMessage?.attachmentName,
        caption: _currentMessage?.content,
      );

  void _toast(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return _empty(context);
    final c = context.colors;
    // في RTL: الشمال = التالي، واليمين = السابق. في LTR العكس.
    final forwardKey =
        _rtl ? LogicalKeyboardKey.arrowLeft : LogicalKeyboardKey.arrowRight;
    final backKey =
        _rtl ? LogicalKeyboardKey.arrowRight : LogicalKeyboardKey.arrowLeft;
    return Scaffold(
      // الخلفية نفسها هي الكانفس (mediaCanvas): بتبهت مع السحب فيبان
      // الشات اللي ورا. السكافولد نفسه شفاف عشان ده يبان.
      backgroundColor: Colors.transparent,
      // الخلفية هي اللي بتبهت مع السحب (زي واتساب) — مش `Opacity` على
      // الشاشة كلها، اللي كان بيفتح saveLayer على 1224×2720 في كل فريم
      // سحب على Mali-G57 MC2. الصورة والتحكم بيفضلوا واضحين.
      body: Container(
        color: c.mediaCanvas.withValues(
          alpha: (1 - _kCanvasFade * _dragProgress).clamp(0.0, 1.0),
        ),
          child: SafeArea(
        // CallbackShortcuts برّه الـFocus: مفاتيح الكيبورد بتطلع من الـfocus
        // node اللي عليه التركيز لفوق، فلو كان جوه ماكانش هيشوفها.
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            SingleActivator(forwardKey): _next,
            SingleActivator(backKey): _previous,
          },
          child: Focus(
            autofocus: true,
            child: Stack(
              children: <Widget>[
                // سحب رأسي لإغلاق العارض (صف ٣١): الصورة بتتبع الصباع
                // لحظي وتصغر لحد 0.85، والخلفية شفافيتها بتقل. إفلات قبل
                // العتبة = رجوع 200ms، وبعدها = إغلاق 120ms.
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onVerticalDragUpdate: (details) {
                    // اللمس أثناء أنيميشن رجوع بيلغيه وياخد مكانه.
                    if (_dragAnim.isAnimating) _dragAnim.stop();
                    setState(() => _dragY += details.delta.dy);
                  },
                  onVerticalDragEnd: (details) {
                    final velocity = details.primaryVelocity ?? 0;
                    final far = _dragY.abs() > _dismissThreshold;
                    // رمية سريعة لتحت/فوق بتقفل من غير ما توصل العتبة.
                    final flung = velocity.abs() > _dismissFling;
                    _settleDrag(close: far || flung);
                  },
                  onVerticalDragCancel: () => _settleDrag(close: false),
                  child: Transform.translate(
                    offset: Offset(0, _dragY),
                    child: Transform.scale(
                      scale: 1 - _kDragScaleDrop * _dragProgress,
                      child: PageView.builder(
                  controller: _pages,
                  // الماوس مش من أجهزة السحب الافتراضية في PageView، فالسحب
                  // على الديسكتوب ما كانش بيعمل حاجة خالص.
                  scrollBehavior: ScrollConfiguration.of(context).copyWith(
                    dragDevices: <PointerDeviceKind>{
                      PointerDeviceKind.touch,
                      PointerDeviceKind.mouse,
                      PointerDeviceKind.trackpad,
                      PointerDeviceKind.stylus,
                      PointerDeviceKind.invertedStylus,
                    },
                  ),
                  itemCount: widget.items.length,
                  // العداد ما يعديش الإجمالي أبدًا: أي index برّه المدى بيتقص.
                  onPageChanged: (i) {
                    setState(
                      () => _index = i.clamp(0, widget.items.length - 1),
                    );
                    // الصفحة اتغيّرت: نافذة اللينكات بتتحرك معاها بدل ما
                    // تفضل على مكان الفتح الأول.
                    _warmThumbUrls();
                    _warmUrls();
                  },
                  itemBuilder: (context, index) {
                    final item = widget.items[index];
                    // Listener مش GestureDetector: الـInteractiveViewer بيمسك
                    // الـpointer في الـarena، فأي GestureDetector (برّه أو جوّه)
                    // ماكانش بياخد الدبل تاب خالص. الـListener بيشوف الضغطات
                    // كلها من غير ما ينافس.
                    return Listener(
                      // opaque: الدبل تاب لازم يوصل حتى لو الضغط على فراغ
                      // حوالين الصورة مش على الصورة نفسها.
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: (event) {
                        _onPointerDownRaw(index, event);
                        _onPointerDown(
                          index,
                          event.position,
                          MediaQuery.of(context),
                        );
                      },
                      onPointerMove: _onPointerMoveRaw,
                      onPointerUp: _onPointerEndRaw,
                      onPointerCancel: _onPointerEndRaw,
                      child: ValueListenableBuilder<Matrix4>(
                        valueListenable: _controllerFor(index),
                        builder: (context, matrix, _) {
                          final zoomed = matrix.getMaxScaleOnAxis() > 1.01;
                          // مش مكبّرة: الـInteractiveViewer بيتعزّل عن اللمس
                          // (IgnorePointer) فالسحب بيروح للـPageView ويقلّب.
                          //
                          // قبل كده كان بيمسك السحب دايمًا ويفوز على الـPageView
                          // في الـgesture arena، فالتقليب بالسحب كان واقف
                          // تمامًا — باللمس والماوس الاتنين. لما تكون مكبّرة،
                          // التحريك جوّه الصورة هو المطلوب، فبيرجع يشتغل.
                          return IgnorePointer(
                            ignoring: !zoomed,
                            child: InteractiveViewer(
                              transformationController: _controllerFor(index),
                              minScale: 1,
                              maxScale: 4,
                              panEnabled: zoomed,
                              scaleEnabled: zoomed,
                              boundaryMargin:
                                  const EdgeInsets.all(double.infinity),
                              child: Padding(
                                padding: _frame(context),
                                child: Center(
                                  // «تدوير»: ربع لفة لكل ضغطة على الصورة
                                  // الحالية، من غير أي تعديل على الملف.
                                  child: RotatedBox(
                                    quarterTurns: _turns[index] ?? 0,
                                    child: _image(context, index, item),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: _topBar(context),
                ),
                Positioned(
                  bottom: 0,
                  left: 0,
                  right: 0,
                  child: _bottomBar(context),
                ),
                // أسهم على الشاشة زي واتساب ويب: تظهر لما فيه صورة قبل أو بعد.
                if (widget.items.length > 1) ...<Widget>[
                  PositionedDirectional(
                    start: context.spacing.xs,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _safeIndex > 0
                          ? _navArrow(
                              context,
                              icon: _rtl
                                  ? Icons.chevron_right_rounded
                                  : Icons.chevron_left_rounded,
                              tooltip: 'السابق',
                              onPressed: _previous,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  PositionedDirectional(
                    end: context.spacing.xs,
                    top: 0,
                    bottom: 0,
                    child: Center(
                      child: _safeIndex < widget.items.length - 1
                          ? _navArrow(
                              context,
                              icon: _rtl
                                  ? Icons.chevron_left_rounded
                                  : Icons.chevron_right_rounded,
                              tooltip: 'التالي',
                              onPressed: _next,
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  /// زرار سهم دائري فوق الصورة.
  Widget _navArrow(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onPressed,
  }) {
    final c = context.colors;
    return Material(
      color: c.shadowColor.withValues(alpha: Opacities.a35),
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, color: c.onMedia),
      ),
    );
  }

  /// إطار الصورة: هامش صغير حوالينها، ومسافة فوق وتحت بمقدار الشريطين،
  /// فالصورة تبان كاملة ومتتغطّاش بالشريط العلوي أو السفلي.
  EdgeInsetsDirectional _frame(BuildContext context) {
    final spacing = context.spacing;
    return EdgeInsetsDirectional.only(
      top: ChatHeaderMetrics.barHeight + spacing.md,
      bottom: spacing.md * 2 + context.sizes.touchTargetMin + spacing.sm,
      start: spacing.sm,
      end: spacing.sm,
    );
  }

  /// اقتطاع آمن لسطر واحد: أطول بادئة تدخل + «…»، وبعدين أي قوس فاتح
  /// فضل معلّق في الآخر بيتشال — عشان الاسم ما يتقطعش في نص قوس.
  String _fitOneLine(
    BuildContext context,
    String text,
    TextStyle style,
    double maxWidth,
  ) {
    if (maxWidth <= 0) return '';
    final TextDirection dir = Directionality.of(context);
    TextPainter layout(String value) => TextPainter(
          text: TextSpan(text: value, style: style),
          textDirection: dir,
          maxLines: 1,
        )..layout(maxWidth: maxWidth);

    final TextPainter full = layout(text);
    final bool fits = !full.didExceedMaxLines;
    full.dispose();
    if (fits) return text;

    String cut = text;
    while (cut.isNotEmpty) {
      cut = cut.substring(0, cut.length - 1).trimRight();
      final TextPainter probe = layout('$cut…');
      final bool ok = !probe.didExceedMaxLines;
      probe.dispose();
      if (ok) break;
    }
    while (cut.isNotEmpty &&
        (cut.endsWith('(') ||
            cut.endsWith('[') ||
            cut.endsWith('{') ||
            cut.endsWith('«'))) {
      cut = cut.substring(0, cut.length - 1).trimRight();
    }
    return cut.isEmpty ? '' : '$cut…';
  }

  // ─────────────── الشريط العلوي (زي الفيديو المرجعي) ───────────────
  //
  // سهم رجوع في اليمين (بداية RTL)، عنوان سطرين (اسم المرسل واسم
  // المحادثة)، وعلى الشمال ٤ أيقونات بالترتيب: تمييز بنجمة، تدوير،
  // تحميل، ⋮. الشريط القديم كان X + اسم المرسل + العدّاد بس، ومكانش فيه
  // أي فعل على الميديا غير الشريط السفلي.

  Widget _topBar(BuildContext context) {
    final c = context.colors;
    final ChatMessage? message = _currentMessage;
    final bool starred = message != null && _isStarred(message);
    final bool busy = _saving.contains(_current.path);
    return Container(
      constraints: const BoxConstraints(minHeight: ChatHeaderMetrics.barHeight),
      padding: EdgeInsetsDirectional.only(
        top: context.spacing.xs,
        start: context.spacing.xs,
        end: context.spacing.xs,
        bottom: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[c.mediaScrimSoft, Colors.transparent],
        ),
      ),
      child: Row(
        children: <Widget>[
          // اسم واحد للزر: `IconButton` بـ`tooltip` بيعمل عقدة الوصول
          // بنفسه. الـ`Semantics(label:)` اللي كان حواليه كان بيضيف اسم
          // تاني فوقه، فقارئ الشاشة كان بيقول «رجوع رجوع».
          IconButton(
            tooltip: 'رجوع',
            icon: Icon(Icons.arrow_back, color: c.onMedia),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          // عنوان سطرين زي الفيديو: اسم المرسل فوق (والعدّاد جنبه)،
          // وتحته اسم المحادثة على سطر كامل. العدّاد كان على سطر الاسم
          // فكان بياخد نص العرض والاسم بيتقص لـ«وصف ا…».
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_current.senderName.isNotEmpty ||
                    widget.items.length > 1)
                  Row(
                    children: <Widget>[
                      if (_current.senderName.isNotEmpty)
                        Flexible(
                          child: Text(
                            _current.senderName,
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.clip,
                            style: context.typography.chatTitle
                                .copyWith(color: c.onMedia),
                          ),
                        ),
                      if (_current.senderName.isNotEmpty &&
                          widget.items.length > 1)
                        SizedBox(width: context.spacing.sm),
                      if (widget.items.length > 1)
                        Text(
                          '${Ar.number(_safeIndex + 1)} من ${Ar.number(widget.items.length)}',
                          // خط الشات مش خط الواجهة: Cairo بيرسم «٢»
                          // كزاوية حادة، وعلى 12.5 بتتقري مربع. Noto Sans
                          // Arabic بيرسمها رقم واضح (نفس الخط اللي
                          // بيستخدمه نص الرسايل).
                          style: digitText(
                            context.typography.meta
                                .copyWith(color: c.onMediaDim),
                          ),
                        ),
                    ],
                  ),
                if (widget.chatTitle.isNotEmpty)
                  LayoutBuilder(
                    builder: (BuildContext context, BoxConstraints box) {
                      final TextStyle style = context.typography.meta
                          .copyWith(color: c.onMediaDim);
                      // الاقتطاع بإيدينا مش بـTextOverflow: الـellipsis
                      // الافتراضي كان بيقطع «وصف المعان (أنت)» عند القوس
                      // فيطلع «وصف المعان (…» بقوس فاتح لوحده.
                      final String title = _fitOneLine(
                        context,
                        widget.chatTitle,
                        style,
                        box.maxWidth,
                      );
                      return Text(
                        title,
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.clip,
                        style: style,
                      );
                    },
                  ),
              ],
            ),
          ),
          if (message != null && widget.onStar != null)
            IconButton(
              tooltip: starred ? 'إزالة التمييز' : 'تمييز بنجمة',
              icon: Icon(
                starred ? Icons.star_rounded : Icons.star_border_rounded,
                color: starred ? c.accentGold : c.onMedia,
              ),
              onPressed: () => unawaited(_toggleStar()),
            ),
          IconButton(
            tooltip: 'تدوير',
            icon: Icon(Icons.rotate_right_rounded, color: c.onMedia),
            onPressed: _rotate,
          ),
          if (busy)
            Padding(
              padding: EdgeInsets.all(context.spacing.sm),
              child: SizedBox(
                width: Sizes.iconMd,
                height: Sizes.iconMd,
                child: CircularProgressIndicator(
                  strokeWidth: context.sizes.borderWidth,
                  color: c.accentGold,
                ),
              ),
            )
          else
            IconButton(
              tooltip: 'تحميل',
              icon: Icon(Icons.download_rounded, color: c.onMedia),
              onPressed: () => unawaited(_download()),
            ),
          _moreButton(context),
        ],
      ),
    );
  }

  /// قائمة ⋮. كل عنصر هنا بيفتح على حاجة شغالة فعلًا؛ العنصر اللي مفيش
  /// له مسار في التطبيق ما بيتبنيش أصلًا (مش بيتعرض معطّل).
  Widget _moreButton(BuildContext context) {
    final c = context.colors;
    final ChatMessage? message = _currentMessage;
    final bool starred = message != null && _isStarred(message);
    final List<PopupMenuEntry<_ViewerAction>> entries =
        <PopupMenuEntry<_ViewerAction>>[
      if (message != null && widget.onEdit != null)
        _menuItem(context, _ViewerAction.edit, 'تعديل', Icons.edit_outlined),
      _menuItem(context, _ViewerAction.share, 'مشاركة', Icons.share_outlined),
      // على الويب: مسار بديل للتنزيل لما الـfetch يتفوّت (CORS، تحويل،
      // ملف كبير). المتصفح بيعرض الملف في تاب جديد والمستخدم يحفظه من
      // هناك — من غير ما نلمس البايتات.
      if (kIsWeb)
        _menuItem(
          context,
          _ViewerAction.openInNewTab,
          'فتح في تاب جديد',
          Icons.open_in_new_rounded,
        ),
      if (message != null && widget.onForward != null)
        _menuItem(
          context,
          _ViewerAction.forward,
          'تحويل',
          Icons.forward_outlined,
        ),
      if (message != null && widget.onStar != null)
        _menuItem(
          context,
          _ViewerAction.star,
          starred ? 'إزالة التمييز' : 'التمييز بنجمة',
          Icons.star_border_rounded,
        ),
      if (message != null && widget.onViewInChat != null)
        _menuItem(
          context,
          _ViewerAction.viewInChat,
          'عرض في الدردشة',
          Icons.chat_bubble_outline_rounded,
        ),
      // «إنشاء ملصق» شغال من العارض نفسه: بيقص الصورة ويحفظها في
      // «ملصقاتي» — مش محتاج كول-باك من الشات. على الويب مفيش ملف محلي
      // نقراه، فالعنصر ما بيظهرش.
      if (message != null && !kIsWeb)
        _menuItem(
          context,
          _ViewerAction.createSticker,
          'إنشاء ملصق',
          Icons.emoji_emotions_outlined,
        ),
      if (message != null && widget.onDelete != null) ...<PopupMenuEntry<_ViewerAction>>[
        const PopupMenuDivider(),
        _menuItem(
          context,
          _ViewerAction.delete,
          'حذف',
          Icons.delete_outline_rounded,
        ),
      ],
    ];
    // `AppMenuButton` بدل `PopupMenuButton`: القايمة كانت بتفتح على خلفية
    // شفافة فوق الصورة/الفيديو، فبنودها كانت بتتقري مع الصورة وراها.
    return AppMenuButton<_ViewerAction>(
      tooltip: 'خيارات',
      icon: Icons.more_vert,
      color: c.onMedia,
      menuColor: c.surface,
      onSelected: _onAction,
      itemBuilder: (BuildContext context) => entries,
    );
  }

  PopupMenuItem<_ViewerAction> _menuItem(
    BuildContext context,
    _ViewerAction action,
    String label,
    IconData icon,
  ) {
    return PopupMenuItem<_ViewerAction>(
      value: action,
      child: Row(
        children: <Widget>[
          Icon(icon, size: Sizes.iconSm, color: context.colors.textSecondary),
          SizedBox(width: context.spacing.sm),
          Text(label, style: context.typography.body),
        ],
      ),
    );
  }

  void _onAction(_ViewerAction action) {
    switch (action) {
      case _ViewerAction.edit:
        unawaited(runMessageAction(widget.onEdit));
      case _ViewerAction.share:
        unawaited(_share());
      case _ViewerAction.openInNewTab:
        unawaited(_openInNewTab());
      case _ViewerAction.forward:
        unawaited(runMessageAction(widget.onForward));
      case _ViewerAction.star:
        unawaited(_toggleStar());
      case _ViewerAction.viewInChat:
        unawaited(_viewInChat());
      case _ViewerAction.createSticker:
        unawaited(_createSticker());
      case _ViewerAction.delete:
        unawaited(runMessageAction(widget.onDelete));
    }
  }

  bool _isStarred(ChatMessage message) =>
      _starred[message.id] ?? (widget.isStarred?.call(message) ?? false);

  Future<void> _toggleStar() async {
    final ChatMessage? message = _currentMessage;
    final Future<bool> Function(ChatMessage)? handler = widget.onStar;
    if (message == null || handler == null) return;
    final bool before = _isStarred(message);
    final bool changed = await runMessageAction(handler);
    if (!mounted) return;
    if (!changed) {
      // النجمة كانت بتضغط ومفيش أي حاجة بتحصل: لا تغيير ولا رسالة. لو
      // النت قطع، الزرار كان بيبان ميت في كل صورة.
      _toast('مش قادر أعدّل النجمة — جرّب تاني');
      return;
    }
    setState(() => _starred[message.id] = !before);
  }

  /// «عرض في الدردشة»: الشات هو اللي بيعرف يوصل للرسالة، والعارض بيقفل
  /// لو الشات قال إنه لاقاها.
  Future<void> _viewInChat() async {
    final Future<bool> Function(ChatMessage)? handler = widget.onViewInChat;
    if (handler == null) return;
    final bool found = await runMessageAction(handler);
    if (!mounted || !found) return;
    Navigator.of(context).maybePop();
  }

  /// «إنشاء ملصق»: بيفتح محرّر القص على نفس الصورة اللي في العارض،
  /// وبيحفظ في حزمة «ملصقاتي» اللي شيت الملصقات بيقرا منها.
  Future<void> _createSticker() async {
    final ChatMessage? message = _currentMessage;
    if (message == null || kIsWeb) return;
    final File? file = await _fileFor(_current.path);
    if (!mounted) return;
    if (file == null) {
      _toast('مش قادر أجهّز الصورة — اتأكد إنها اتحمّلت وجرّب تاني');
      return;
    }
    final CreatedSticker? created =
        await Navigator.of(context).push<CreatedSticker>(
      MaterialPageRoute<CreatedSticker>(
        builder: (_) => StickerEditorScreen(image: file),
      ),
    );
    if (!mounted || created == null) return;
    _toast('اتحفظ في «${StickerEditorScreen.myStickersPackName}»');
  }

  /// تدوير الصورة ٩٠° — فعل محلي على العرض، مش بيعدّل الملف.
  void _rotate() {
    setState(() {
      _turns[_safeIndex] = ((_turns[_safeIndex] ?? 0) + 1) % 4;
    });
  }

  /// التحميل من الأيقونة: نفس مسار الحفظ، بس بعلامة «بيتحمّل» على
  /// الأيقونة لحد ما يخلص (نجاح أو فشل).
  Future<void> _download() async {
    final String path = _current.path;
    if (_saving.contains(path)) return;
    setState(() => _saving.add(path));
    try {
      await _save();
    } finally {
      if (mounted) setState(() => _saving.remove(path));
    }
  }

  Future<void> _react(String emoji) async {
    final ChatMessage? message = _currentMessage;
    final Future<bool> Function(ChatMessage, String)? handler = widget.onReact;
    if (message == null || handler == null) return;
    final String? before = _reactions[message.id];
    setState(() {
      _pickerOpen = false;
      if (before == emoji) {
        _reactions.remove(message.id);
      } else {
        _reactions[message.id] = emoji;
      }
    });
    final bool ok = await handler(message, emoji);
    if (!mounted || ok) return;
    // الريبو رفض: نرجّع الحالة اللي كانت.
    setState(() {
      if (before == null) {
        _reactions.remove(message.id);
      } else {
        _reactions[message.id] = before;
      }
    });
  }

  // ─────────────── الشريط السفلي: تفاعل + «رد» ───────────────
  //
  // في الفيديو المرجعي الشريط ده قرص مستدير فيه «رد» في البداية (يمين في
  // RTL) و👍 ❤️ ومنتقي إيموجي في النهاية. زر «رد» وردود التفاعل بيتحكموا
  // بالكول-باكات: لو الشات ما وصّلهمش، العنصر ما بيتبنيش — مفيش زرار
  // بيفتح على الفاضي.

  Widget _bottomBar(BuildContext context) {
    final ChatMessage? current = _currentMessage;
    if (current == null) return const SizedBox.shrink();
    final ChatMessage message = current;
    final bool canReact = widget.onReact != null;
    final bool canReply = widget.onReply != null;
    if (!canReact && !canReply) return const SizedBox.shrink();
    final c = context.colors;
    final String? mine = _reactions[message.id];
    return Container(
      margin: EdgeInsetsDirectional.only(
        start: context.spacing.md,
        end: context.spacing.md,
        bottom: context.spacing.md,
      ),
      padding: EdgeInsets.all(context.spacing.xs),
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: 0x80 / 255),
        borderRadius: BorderRadius.circular(Radii.r24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (mine != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                key: const ValueKey<String>('viewer-my-reaction'),
                margin: EdgeInsets.only(bottom: context.spacing.xs),
                padding: EdgeInsets.symmetric(
                  horizontal: context.spacing.sm,
                  vertical: context.spacing.xs,
                ),
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(Radii.pill),
                ),
                child: Text(mine, style: context.typography.body),
              ),
            ),
          if (canReact && _pickerOpen) _pickerRow(context),
          Row(
            children: <Widget>[
              // على 320dp القرص الواسع كان بياخد الشريط كله ويبان كأنه
              // خانة كتابة فيها حرف واحد («رد» بتتقص لـ«ر»). على العرض
              // الضيق «رد» بيبقى أيقونة بنفس اللمسة ونفس الـkey.
              if (canReply)
                _narrow(context)
                    ? _replyPill(context)
                    : Expanded(child: _replyPill(context)),
              if (canReact) ...<Widget>[
                SizedBox(width: context.spacing.xs),
                _emojiButton(context),
                for (final emoji in _quickEmojis) _quickReaction(context, emoji),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// عرض ضيق: الشريط السفلي بيضيق عن إنه يشيل قرص «رد» واسع.
  bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width < _narrowViewerWidth;

  Widget _replyPill(BuildContext context) {
    final c = context.colors;
    if (_narrow(context)) {
      return Tooltip(
        message: 'رد',
        child: Material(
          color: c.card,
          shape: const CircleBorder(),
          child: InkWell(
            key: const ValueKey<String>('viewer-reply'),
            customBorder: const CircleBorder(),
            onTap: () {
              final ChatMessage? message = _currentMessage;
              final void Function(ChatMessage)? handler = widget.onReply;
              if (message == null || handler == null) return;
              handler(message);
              Navigator.of(context).maybePop();
            },
            child: SizedBox(
              width: Sizes.touchTargetMin,
              height: Sizes.touchTargetMin,
              child: Icon(
                Icons.reply_rounded,
                textDirection: TextDirection.rtl,
                size: Sizes.iconMd,
                color: context.colors.onMedia,
              ),
            ),
          ),
        ),
      );
    }
    return Tooltip(
      message: 'رد',
      child: Material(
      color: Colors.transparent, // design-lint: ok
      child: InkWell(
        key: const ValueKey<String>('viewer-reply'),
        borderRadius: BorderRadius.circular(Radii.r24),
        onTap: () {
          final ChatMessage? message = _currentMessage;
          final void Function(ChatMessage)? handler = widget.onReply;
          if (message == null || handler == null) return;
          handler(message);
          // زي واتساب: الرد بيرجّعك للشات عشان تكتب وهو مقتبس.
          Navigator.of(context).maybePop();
        },
        child: Container(
          height: Sizes.touchTargetMin,
          // القرص بيمتد بعرض الشريط (Expanded فوقه)، فالنص لازم يقف في
          // أوله (يمين في RTL) مش في نص صندوق فاضي ١٢٩٢px — ده اللي كان
          // بيخلي الزر يبان كأنه حقل فاضي أو حرف ناقص.
          alignment: AlignmentDirectional.centerStart,
          padding: const EdgeInsets.symmetric(horizontal: Space.u16),
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(Radii.r24),
          ),
          child: Text(
            'رد',
            style: _mediaText(context).copyWith(color: c.onMediaDim),
          ),
        ),
      ),
      ),
    );
  }

  Widget _emojiButton(BuildContext context) {
    return IconButton(
      key: const ValueKey<String>('viewer-emoji'),
      tooltip: 'تفاعل',
      onPressed: () => setState(() => _pickerOpen = !_pickerOpen),
      icon: Icon(Icons.add_reaction_outlined, color: context.colors.onMedia),
    );
  }

  Widget _quickReaction(BuildContext context, String emoji) {
    final ChatMessage? message = _currentMessage;
    final bool selected =
        message != null && _reactions[message.id] == emoji;
    return InkWell(
      key: ValueKey<String>('viewer-react-$emoji'),
      // كبسولة: زرار إيموجي أيقوني في العارض، مش زرار نص (قاعدة الاستدارة).
      borderRadius: BorderRadius.circular(Radii.pill),
      onTap: () => unawaited(_react(emoji)),
      child: Container(
        padding: EdgeInsets.all(context.spacing.xs),
        decoration: selected
            ? BoxDecoration(
                color: context.colors.accentGold
                    .withValues(alpha: Opacities.a20),
                shape: BoxShape.circle,
              )
            : null,
        child: Text(
          emoji,
          style: TextStyle(fontSize: Sizes.iconMd, color: context.colors.onMedia),
        ),
      ),
    );
  }

  Widget _pickerRow(BuildContext context) {
    return Container(
      key: const ValueKey<String>('viewer-picker'),
      margin: EdgeInsets.only(bottom: context.spacing.xs),
      padding: EdgeInsets.symmetric(
        horizontal: context.spacing.xs,
        vertical: context.spacing.xs,
      ),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final emoji in _pickerEmojis)
            InkWell(
              key: ValueKey<String>('viewer-pick-$emoji'),
              // كبسولة: زرار إيموجي أيقوني، زي اللي فوقه (قاعدة الاستدارة).
              borderRadius: BorderRadius.circular(Radii.pill),
              onTap: () => unawaited(_react(emoji)),
              child: Padding(
                padding: EdgeInsets.all(context.spacing.xs),
                child: Text(
                  emoji,
                  style: TextStyle(
                    fontSize: Sizes.iconLg,
                    color: context.colors.textPrimary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// نص فوق الميديا: أبيض بظل خفيف عشان يبان على أي صورة.
  TextStyle _mediaText(BuildContext context) {
    final c = context.colors;
    return context.typography.body.copyWith(
      color: c.onMedia,
      shadows: <Shadow>[
        Shadow(
          color: c.scrim,
          blurRadius: context.sizes.textShadowBlur,
          offset: context.sizes.textShadowOffset,
        ),
      ],
    );
  }

  /// عرض فك الترميز: عرض الشاشة بالبكسل الفيزيائي.
  ///
  /// صورة ٤٠٠٠ بكسل بتتفك في الذاكرة ٤٠٠٠×٣٠٠٠×٤ بايت ≈ ٤٨ ميجا، والشاشة
  /// مش بتعرض غير ١٠٨٠–١٤٤٠ بكسل. الفك بمقاس الشاشة بيوفر ٨–١٦ ضعف الذاكرة
  /// بنفس الشكل على الشاشة.
  int _decodeWidth(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (media == null) return viewerDecodeWidth;
    final width = (media.size.width * media.devicePixelRatio).round();
    if (width <= 0) return viewerDecodeWidth;
    return width > viewerDecodeWidth ? viewerDecodeWidth : width;
  }

  /// الصورة نفسها: من الملف المحلي، وعلى الويب من اللينك الموقّع.
  /// الصورة المعروضة: المصغّرة تحت (لو موجودة) والصورة الكاملة فوقها.
  ///
  /// المصغّرة بتبان فورًا، والكاملة بتيجي بعدها؛ والسبينر بيفضل جوّه الإطار
  /// على الصورة الكبيرة بس، مش شاشة لودينج.
  Widget _image(BuildContext context, int index, MediaViewerItem item) {
    // الفيديو ليه مشغّل كامل جوه العارض نفسه: شريط تقدم بيتسحب، وقت،
    // تشغيل/إيقاف، تقديم/تأخير ١٠ ثواني، كتم وسرعة. نفس الملف اللي
    // المصغّرة بتقراه (media cache) فمفيش تنزيل تاني.
    if (isVideoItem(item)) {
      return ViewerVideoPane(
        key: ValueKey<String>('viewer-video-$index'),
        path: item.path,
        thumbPath: item.thumbPath,
        resolve: _fileFor,
        resolveUrl: widget.resolveUrl,
        startAt: index == widget.initialIndex
            ? widget.initialVideoPosition
            : null,
        onDismiss: () => Navigator.of(context).maybePop(),
      );
    }
    final thumb = item.thumbPath;
    final full = _fullImage(context, index, item);
    if (thumb == null || thumb.isEmpty) return full;
    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        if (kIsWeb) _thumbNetwork(context, index) else _thumbFile(context, thumb),
        full,
      ],
    );
  }

  /// المصغّرة على الويب: لينك موقّع زي الأصل، ولو فشلت بنسيب الأصل يكمّل.
  Widget _thumbNetwork(BuildContext context, int index) {
    final url = _thumbUrls[index];
    if (url == null || url.isEmpty) return const SizedBox.shrink();
    return Image.network(
      url,
      fit: BoxFit.scaleDown,
      cacheWidth: _decodeWidth(context),
      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
    );
  }

  /// المصغّرة على الموبايل: ملف من الكاش أو تنزيل صغير.
  Widget _thumbFile(BuildContext context, String path) {
    return FutureBuilder<File?>(
      future: _fileFor(path),
      builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
        final file = snapshot.data;
        if (file == null) return const SizedBox.shrink();
        return Image.file(
          file,
          fit: BoxFit.scaleDown,
          cacheWidth: _decodeWidth(context),
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        );
      },
    );
  }

  Widget _fullImage(BuildContext context, int index, MediaViewerItem item) {
    if (kIsWeb) {
      final url = _urls[index];
      if (url == null || url.isEmpty) {
        return _spinner(context);
      }
      // الصغيرة بتتقري في النص: BoxFit.scaleDown بيمنع التمدد.
      return Image.network(
        url,
        fit: BoxFit.scaleDown,
        cacheWidth: _decodeWidth(context),
        // ممنوع شاشة سودة: سبينر لحد ما الصورة توصل، وبعدها fade قصير.
        loadingBuilder: (context, child, progress) {
          if (progress == null) return child;
          return _spinner(context);
        },
        frameBuilder: (context, child, frame, wasSyncLoaded) {
          if (wasSyncLoaded || frame != null) {
            return AnimatedOpacity(
              opacity: 1,
              duration: context.motion.fast,
              child: child,
            );
          }
          return _spinner(context);
        },
        errorBuilder: (_, __, ___) => _broken(context),
      );
    }
    // `item.path` مسار تخزين جوه الباكت، مش ملف على الجهاز: لازم يتحوّل
    // لملف محلي الأول. من غير كده كل صورة بتفتح مكسورة على أندرويد.
    return FutureBuilder<File?>(
      future: _fileFor(item.path),
      builder: (BuildContext context, AsyncSnapshot<File?> snapshot) {
        final file = snapshot.data;
        if (file == null) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return _waiting(context, item.path);
          }
          return _broken(context);
        }
        return Image.file(
          file,
          fit: BoxFit.scaleDown,
          gaplessPlayback: true,
          // نفس سبب المعاينة: فك ترميز كامل لصورة كبيرة بيوقع التطبيق.
          cacheWidth: _decodeWidth(context),
          errorBuilder: (_, __, ___) => _broken(context),
        );
      },
    );
  }

  /// المسارات اللي سيبنا الانتظار عليها بعد ما عدّت المهلة.
  final Set<String> _gaveUpPaths = <String>{};

  /// سبب فشل الصورة الحالي — النص اللي بيتعرض في [_broken].
  ///
  /// بيتحط لما الصورة تستسلم (watchdog أو timeout) وبيتصفّر في
  /// [_retryCurrent] عشان إعادة المحاولة تبدأ نضيفة.
  String? _failure;

  /// المسارات اللي فيه لها سلسلة عدّ شغالة (سلسلة واحدة لكل مسار).
  final Set<String> _waitChains = <String>{};

  /// ساعة لكل مسار بدل ختم الفريمات: العدّ بقى بمؤقّت، و`currentSystemFrameTimeStamp`
  /// ما بيتحركش من غير إطارات، فمينفعش يبقى مصدر الوقت هنا.
  final Map<String, Stopwatch> _waitStartedAt = <String, Stopwatch>{};

  /// مؤقّت العدّ لكل مسار. بيتشال في [dispose] عشان ما يفضلش معلّق (ده
  /// اللي كان بيكسر `!timersPending` في الاختبارات).
  final Map<String, Timer> _waitTimers = <String, Timer>{};

  /// مهلة انتظار الصورة — زمن حقيقي مش عدد فريمات.
  static const Duration _resolveTimeout =
      Duration(seconds: 20); // design-lint: ok (مهلة شبكة، مش حركة)

  /// سبينر التحميل بسقف زمني، بمؤقّت واحد كل ٢٥٠ms.
  ///
  /// قبل كده كان بيجدول `addPostFrameCallback` **كل إطار** طوال مدة
  /// التحميل: ٦٠-١٢٠ استدعاء في الثانية، والشاشة مش محتاجة تعرف إن الصورة
  /// لسه ما وصلتش غير ٤ مرات في الثانية. الأسوأ إن الإطارات المستمرة
  /// بتمنع الواجهة من السكون فبتستهلك بطارية وتسخّن الجهاز على معرض بطيء.
  ///
  /// المؤقّت بيتشال في [dispose] وفي [_retryCurrent]، فمفيش `Timer` معلّق
  /// بعد قفل الشاشة (نفس السبب اللي كان مخلي العدّ على الفريمات في الأول).
  Widget _waiting(BuildContext context, String path) {
    if (_gaveUpPaths.contains(path)) {
      // انتظار طويل: السبب الحقيقي بدل النص العام.
      _failure ??= 'الصورة واخدة وقت طويل — جرّب تاني';
      return _broken(context);
    }
    // سلسلة عدّ واحدة لكل مسار — **وبتترمّم لوحدها**: لو المسار في
    // `_waitChains` ومفيش مؤقّت شغال (اتشال في dispose/إعادة محاولة، أو
    // السلسلة انتهت من غير ما تسجّل استسلام)، الكود القديم كان بيرجّع
    // سبينر من غير أي مؤقّت = سبينر بيلف للأبد على شاشة سودا. الشرط ده
    // بيعيد التسليح بدل ما يعلّق.
    if (_waitChains.add(path) || !_waitTimers.containsKey(path)) {
      final Stopwatch watch = Stopwatch()..start();
      _waitStartedAt[path] = watch;
      void step() {
        if (!mounted || _gaveUpPaths.contains(path)) return;
        if (watch.elapsed >= _resolveTimeout) {
          _waitTimers.remove(path);
          setState(() => _gaveUpPaths.add(path));
          return;
        }
      _waitTimers[path] = Timer(Timeouts.retryBackoff, step);
      }

      _waitTimers[path] = Timer(Timeouts.retryBackoff, step);
    }
    return _spinner(context);
  }

  /// سبينر التحميل: مقاس [Sizes.iconXl] بلون العلامة الذهبي على الكانفس.
  Widget _spinner(BuildContext context) => Center(
        child: SizedBox(
          width: context.sizes.iconXl,
          height: context.sizes.iconXl,
          child: CircularProgressIndicator(
            strokeWidth: context.sizes.borderWidth,
            color: context.colors.accentGold,
          ),
        ),
      );

  /// صورة مكسورة: أيقونة + سبب + إعادة محاولة، بدل أيقونة ساكتة.
  Widget _broken(BuildContext context) {
    final c = context.colors;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.broken_image_outlined,
            color: c.onMediaDim,
            size: context.sizes.iconXxl,
          ),
          SizedBox(height: context.spacing.sm),
          Text(
            _failure ?? 'الصورة مش متاحة',
            style: context.typography.body.copyWith(color: c.onMediaDim),
          ),
          SizedBox(height: context.spacing.sm),
          OutlinedButton(
            onPressed: _retryCurrent,
            style: OutlinedButton.styleFrom(
              foregroundColor: c.onMedia,
              minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
              side: BorderSide(
                color: c.onMediaBorder,
                width: context.sizes.borderWidth,
              ),
            ),
            child: const Text('جرّب تاني'),
          ),
        ],
      ),
    );
  }

  /// إعادة المحاولة: بننضّف علامات الفشل للمسار الحالي ونعيد البناء.
  void _retryCurrent() {
    final path = _current.path;
    _gaveUpPaths.remove(path);
    _waitChains.remove(path);
    _waitStartedAt.remove(path);
    _waitTimers.remove(path)?.cancel();
    // الـFuture اللي فشل بيفضل محفوظ في `_files`، فإعادة البناء كانت
    // بتقراه تاني بنفس النتيجة وترجّع «الصورة مش متاحة» فورًا — الزر كان
    // ميّت. بنشيله، وبنمسح الملف وسبب الفشل من الكاش، عشان المحاولة
    // الجديدة تنزّل من الأول.
    _files.remove(path);
    unawaited(MediaCache.instance.evict(path));
    if (kIsWeb && widget.resolveUrl != null) {
      // على الويب الفشل غالبًا لينك موقّع ميت: بننسى القديم ونطلب جديد.
      final int index = _safeIndex;
      _urls.remove(index);
      _thumbUrls.remove(index);
      unawaited(widget.resolveUrl!(path).then((String? url) {
        _queueResolvedUrl(index, url, thumb: false);
      }));
    }
    setState(() {});
  }

  /// شاشة فاضية داكنة (العارض اتفتح من غير صور).
  Widget _empty(BuildContext context) {
    final c = context.colors;
    return Scaffold(
      backgroundColor: c.mediaCanvas,
      appBar: AppBar(
        backgroundColor: c.mediaCanvas,
        foregroundColor: c.onMedia,
        elevation: 0,
        // الاسم من الـtooltip بس (شوف التعليق في الشريط العلوي فوق):
        // تكرار الاسم كان بيخلي قارئ الشاشة يقول «رجوع رجوع».
        leading: IconButton(
          tooltip: 'رجوع',
          icon: Icon(Icons.arrow_back, color: c.onMedia),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.photo_library_outlined,
              color: c.onMediaDim,
              size: context.sizes.iconXxl + context.spacing.lg,
            ),
            SizedBox(height: context.spacing.md),
            Text(
              'مفيش صور تتعرض',
              style: context.typography.chatTitle.copyWith(color: c.onMedia),
            ),
            SizedBox(height: context.spacing.xs),
            Text(
              'الصور بقت مش متاحة أو اتمسحت من المحادثة.',
              textAlign: TextAlign.center,
              style: context.typography.subtitle.copyWith(color: c.onMediaDim),
            ),
            SizedBox(height: context.spacing.lg),
            OutlinedButton(
              onPressed: () => Navigator.of(context).maybePop(),
              style: OutlinedButton.styleFrom(
                foregroundColor: c.onMedia,
                minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
                side: BorderSide(
                  color: c.onMediaBorder,
                  width: context.sizes.borderWidth,
                ),
              ),
              child: const Text('رجوع'),
            ),
          ],
        ),
      ),
    );
  }
}


/// طبقة تحكّم الفيديو في العارض: شريط تقدم بيتسحب، وقت حالي/كلي، تشغيل/
/// إيقاف في النص، تقديم/تأخير ١٠ ثواني، كتم، سرعة (١×/١.٥×/٢×)، وإعادة
/// تشغيل في الآخر.
///
/// الودجت دي **بلا حالة تشغيل**: بتاخد القيم والكول-باكس من بره، فبتتختبر
/// لوحدها من غير أي plugin. هي اللي بتملك إخفاء التحكم بعد [hideAfter]
/// والإيماءات: دوسة = إظهار/إخفاء، دوسة مزدوجة = تشغيل/إيقاف، سحب لتحت =
/// قفل.
class ViewerVideoControls extends StatefulWidget {
  const ViewerVideoControls({
    super.key,
    required this.position,
    required this.duration,
    required this.playing,
    required this.ended,
    required this.muted,
    required this.speed,
    required this.onPlayPause,
    required this.onSeek,
    required this.onSkip,
    required this.onMute,
    required this.onSpeed,
    required this.onReplay,
    required this.onDismiss,
    this.child,
    this.hideAfter = const Duration(seconds: 3), // design-lint: ok (مهلة إخفاء تحكم، مش حركة)
  });

  final Duration position;
  final Duration duration;
  final bool playing;
  final bool ended;
  final bool muted;
  final double speed;
  final VoidCallback onPlayPause;
  final ValueChanged<Duration> onSeek;
  final ValueChanged<int> onSkip;
  final VoidCallback onMute;
  final VoidCallback onSpeed;
  final VoidCallback onReplay;
  final VoidCallback onDismiss;
  final Widget? child;
  final Duration hideAfter;

  /// مفتاح التحكم الظاهر — الاختبارات بتستخدمه.
  static const Key controlsKey = ValueKey<String>('viewer-video-controls');
  static const Key playPauseKey = ValueKey<String>('viewer-video-play');
  static const Key seekKey = ValueKey<String>('viewer-video-seek');
  static const Key skipBackKey = ValueKey<String>('viewer-video-skip-back');
  static const Key skipForwardKey = ValueKey<String>('viewer-video-skip-forward');
  static const Key muteKey = ValueKey<String>('viewer-video-mute');
  static const Key speedKey = ValueKey<String>('viewer-video-speed');
  static const Key replayKey = ValueKey<String>('viewer-video-replay');

  @override
  State<ViewerVideoControls> createState() => _ViewerVideoControlsState();
}

class _ViewerVideoControlsState extends State<ViewerVideoControls> {
  bool _visible = true;
  Timer? _hideTimer;
  double _dragDy = 0;

  @override
  void initState() {
    super.initState();
    _restartHideTimer();
  }

  @override
  void didUpdateWidget(ViewerVideoControls old) {
    super.didUpdateWidget(old);
    if (old.playing != widget.playing || old.ended != widget.ended) {
      _restartHideTimer();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _restartHideTimer() {
    _hideTimer?.cancel();
    if (!widget.playing || widget.ended) return;
    _hideTimer = Timer(widget.hideAfter, () {
      if (!mounted) return;
      setState(() => _visible = false);
    });
  }

  void _toggleVisible() {
    setState(() => _visible = !_visible);
    if (_visible) _restartHideTimer();
  }

  @override
  Widget build(BuildContext context) {
    final AppColors c = context.colors;
    final Duration total = widget.duration;
    final Duration pos = widget.position > total ? total : widget.position;
    final double maxMs = total.inMilliseconds.toDouble();
    final double valueMs = pos.inMilliseconds.toDouble().clamp(0, maxMs);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _toggleVisible,
      onDoubleTap: widget.onPlayPause,
      onVerticalDragStart: (_) => _dragDy = 0,
      onVerticalDragUpdate: (DragUpdateDetails d) => _dragDy += d.delta.dy,
      onVerticalDragEnd: (DragEndDetails d) {
        // سحب لتحت بمسافة كفاية (أو بسرعة) = قفل الفيديو.
        final bool fast = (d.primaryVelocity ?? 0) > 700;
        if (_dragDy > 90 || fast) widget.onDismiss();
        _dragDy = 0;
      },
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (widget.child != null) widget.child!,
          IgnorePointer(
            ignoring: !_visible,
            child: AnimatedOpacity(
              key: ViewerVideoControls.controlsKey,
              opacity: _visible ? 1 : 0,
              duration: context.motion.fast,
              child: Container(
                color: c.mediaScrim,
                child: Stack(
                  fit: StackFit.expand,
                  children: <Widget>[
                    // تشغيل/إيقاف في النص، وبيختفي مع باقي التحكم.
                    Center(
                      child: widget.ended
                          ? _roundButton(
                              context,
                              key: ViewerVideoControls.replayKey,
                              icon: Icons.replay_rounded,
                              label: 'إعادة تشغيل الفيديو',
                              onTap: widget.onReplay,
                              size: Sizes.iconHero,
                            )
                          : _roundButton(
                              context,
                              key: ViewerVideoControls.playPauseKey,
                              icon: widget.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              label: widget.playing
                                  ? 'إيقاف الفيديو مؤقتًا'
                                  : 'تشغيل الفيديو',
                              onTap: widget.onPlayPause,
                              size: Sizes.iconHero,
                            ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(start: Space.u32),
                        child: _roundButton(
                          context,
                          key: ViewerVideoControls.skipBackKey,
                          icon: Icons.replay_10_rounded,
                          label: 'رجوع ١٠ ثواني',
                          onTap: () => widget.onSkip(-10),
                        ),
                      ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(end: Space.u32),
                        child: _roundButton(
                          context,
                          key: ViewerVideoControls.skipForwardKey,
                          icon: Icons.forward_10_rounded,
                          label: 'تقديم ١٠ ثواني',
                          onTap: () => widget.onSkip(10),
                        ),
                      ),
                    ),
                    // شريط التقدم + الوقت + الكتم والسرعة، فوق الشريط السفلي
                    // بتاع العارض (حفظ/مشاركة).
                    Align(
                      alignment: AlignmentDirectional.bottomCenter,
                      child: Padding(
                        padding: EdgeInsetsDirectional.only(
                          start: Space.u16,
                          end: Space.u16,
                          bottom: Space.u108,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Text(
                                  Ar.duration(pos),
                                  style: digitText(context.typography.meta
                                      .copyWith(color: c.onMedia)),
                                ),
                                Expanded(
                                  child: Slider(
                                    key: ViewerVideoControls.seekKey,
                                    value: valueMs,
                                    max: maxMs <= 0 ? 1 : maxMs,
                                    onChanged: (double ms) => widget
                                        .onSeek(Duration(milliseconds: ms.round())),
                                  ),
                                ),
                                Text(
                                  Ar.duration(total),
                                  style: digitText(context.typography.meta
                                      .copyWith(color: c.onMediaDim)),
                                ),
                                _roundButton(
                                  context,
                                  key: ViewerVideoControls.muteKey,
                                  label: widget.muted
                                      ? 'إلغاء كتم الصوت'
                                      : 'كتم الصوت',
                                  icon: widget.muted
                                      ? Icons.volume_off_rounded
                                      : Icons.volume_up_rounded,
                                  onTap: widget.onMute,
                                ),
                                TextButton(
                                  key: ViewerVideoControls.speedKey,
                                  onPressed: widget.onSpeed,
                                  child: Text(
                                    _speedLabel(widget.speed),
                                    style: digitText(context.typography.meta
                                        .copyWith(color: c.onMedia)),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _speedLabel(double speed) {
    if (speed == 2) return '٢×';
    if (speed == 1.5) return '١.٥×';
    return '١×';
  }

  /// زرار دائري في طبقة تحكم الفيديو.
  ///
  /// [label] إجباري: الأزرار دي أيقونات بس، ومن غير اسم قارئ الشاشة بيقول
  /// «زرار» لأربعة أزرار متتالية. الـtooltip بيدي الاسم للقارئ كمان،
  /// والـIconButton بيفضل بيفرد منطقة اللمس لـ48dp حتى لو الدايرة 44.
  Widget _roundButton(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    double size = 44,
  }) {
    return IconButton(
      key: key,
      tooltip: label,
      onPressed: onTap,
      icon: Icon(icon, color: context.colors.onMedia),
      iconSize: size * 0.6,
      style: IconButton.styleFrom(
        backgroundColor: context.colors.mediaScrim,
        fixedSize: Size(size, size),
        shape: const CircleBorder(),
      ),
    );
  }
}

/// مشغّل الفيديو جوه العارض: بيملك الـcontroller وبيغذّي [ViewerVideoControls].
///
/// الوقوف عند الخروج مضمون من `dispose` (بيوقف ويفكّ)، والصوت مش بيكمّل
/// لأنه نفس الـcontroller. الملف بييجي من نفس `resolve` بتاع الصور
/// (media cache) فمفيش تنزيل تاني لنفس الفيديو.
class ViewerVideoPane extends StatefulWidget {
  const ViewerVideoPane({
    super.key,
    required this.path,
    required this.resolve,
    required this.onDismiss,
    this.thumbPath,
    this.startAt,
    this.resolveUrl,
  });

  final String path;
  final String? thumbPath;

  /// الثانية اللي التشغيل بيبدأ منها (استكمال من الفقاعة).
  final Duration? startAt;
  final Future<File?> Function(String path) resolve;

  /// الويب بس: اللينك الموقّع للمسار (نفس اللي الصور بتستخدمه). من غيره
  /// المشغّل بياخد مسار التخزين الخام ويفشل.
  final Future<String?> Function(String path)? resolveUrl;
  final VoidCallback onDismiss;

  @override
  State<ViewerVideoPane> createState() => _ViewerVideoPaneState();
}

class _ViewerVideoPaneState extends State<ViewerVideoPane>
    with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  bool _failed = false;
  bool _muted = false;
  double _speed = 1;

  /// سبب الفشل المعروض للمستخدم — رسالة عامة واحدة كانت بتخفي السبب
  /// (لينك مش جاي / تنزيل وقع / ملف مش موجود).
  String? _failure;

  /// تقدّم تنزيل الفيديو على الموبايل (0..1)، null = لسه ما بدأش.
  double? _progress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // التطبيق راح للخلفية أو الشاشة اتقفلت: الفيديو بيقف. قبل كده الصوت
    // كان بيكمل والجهاز مقفول (شات سكرين بيوقف تشغيله هو بس، مش العارض).
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _controller?.pause();
    }
  }

  Future<void> _init() async {
    try {
      final VideoPlayerController controller;
      if (kIsWeb) {
        // الويب مفيش ملف محلي، فالمشغّل لازم لينك موقّع — زي الفقاعة
        // بالظبط. قبل كده كان بيدّي `networkUrl` مسار التخزين الخام
        // (chat/…/clip.mp4) بدل URL، فالتهيئة بترمي على طول وكل فيديو في
        // العارض يقول «مش قادر أشغّل الفيديو ده» بينما نفس الفيديو
        // شغال في الفقاعة (اللي بتوقّع اللينك بنفسها).
        String? url;
        final Future<String?> Function(String)? resolver = widget.resolveUrl;
        if (resolver != null) url = await resolver(widget.path);
        if (url == null || url.isEmpty) {
          url = await MediaService.instance.signedUrl(widget.path);
        }
        if (url == null || url.isEmpty) {
          if (mounted) {
            setState(() {
              _failed = true;
              _failure = 'مش قادر أجيب لينك الفيديو — جرّب تاني';
            });
          }
          return;
        }
        controller = VideoPlayerController.networkUrl(Uri.parse(url));
      } else {
        // الموبايل: البث الأول مش `resolve`. `resolve` بيجيب الملف كله في
        // الرام (`MediaCache.get`)، وفيديو ١٥٠ ميجا معناه ~٣٠٠ ميجا في
        // الذروة لأن اللوحة والفقاعة الاتنين بيحتفظوا بالبايتات.
        File? file;
        if (kStreamViewerVideo) {
          file = await MediaCache.instance.getStreamed(
            widget.path,
            onProgress: (double value) {
              if (!mounted) return;
              setState(() => _progress = value);
            },
          );
        }
        // البث ما نفعش (صيغة مش مدعومة أو مسار مش موجود): بنرجع للطريق
        // القديم بدل ما نفشل.
        file ??= await widget.resolve(widget.path);
        if (file == null || !await file.exists()) {
          if (mounted) {
            setState(() {
              _failed = true;
              _failure = 'مش قادر أنزّل الفيديو — اتأكد من النت وجرّب تاني';
            });
          }
          return;
        }
        controller = VideoPlayerController.file(file);
      }
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      controller.setLooping(false);
      final Duration? startAt = widget.startAt;
      if (startAt != null && startAt > Duration.zero) {
        await controller.seekTo(startAt);
      }
      await controller.play();
      setState(() {
        _controller = controller;
        _progress = null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _failure ??= 'مش قادر أشغّل الفيديو ده — الملف ممكن يكون تالف';
        });
      }
    }
  }

  /// إعادة المحاولة بعد فشل: بترجّع الحالة وتعيد التهيئة من الأول.
  void _retry() {
    if (!mounted) return;
    setState(() {
      _failed = false;
      _failure = null;
      _progress = null;
    });
    unawaited(_init());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // الوقوف قبل الفك: مفيش صوت بيكمل بعد ما الشاشة تتقفل.
    final VideoPlayerController? controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.pause();
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? controller = _controller;
    if (_failed) {
      return Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: Space.u24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                Icons.videocam_off_outlined,
                color: context.colors.onMediaDim,
                size: context.sizes.iconXxl,
              ),
              const SizedBox(height: Space.u8),
              Text(
                _failure ?? 'مش قادر أشغّل الفيديو ده.',
                textAlign: TextAlign.center,
                style: context.typography.body
                    .copyWith(color: context.colors.onMediaDim),
              ),
              const SizedBox(height: Space.u12),
              OutlinedButton(
                onPressed: _retry,
                style: OutlinedButton.styleFrom(
                  foregroundColor: context.colors.onMedia,
                  minimumSize: const Size.fromHeight(Sizes.touchTargetMin),
                  side: BorderSide(
                    color: context.colors.onMediaBorder,
                    width: context.sizes.borderWidth,
                  ),
                ),
                child: const Text('جرّب تاني'),
              ),
            ],
          ),
        ),
      );
    }
    if (controller == null) {
      return Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (widget.thumbPath != null)
            FutureBuilder<File?>(
              future: widget.resolve(widget.thumbPath!),
              builder: (BuildContext context, AsyncSnapshot<File?> snap) {
                final File? file = snap.data;
                if (file == null) return const SizedBox.shrink();
                return Image.file(file, fit: BoxFit.contain);
              },
            ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                CircularProgressIndicator(color: context.colors.accentGold),
                const SizedBox(height: Space.u8),
                // مؤشر مكتوب: سبينر لوحده على شاشة سودا كان بيبان كأن
                // التطبيق واقف، ومفيش أي دليل إن التنزيل شغال.
                Text(
                  _progress == null
                      ? 'بنجهّز الفيديو…'
                      : 'بنزّل الفيديو… ${(_progress! * 100).round()}٪',
                  style: context.typography.meta
                      .copyWith(color: context.colors.onMediaDim),
                ),
              ],
            ),
          ),
        ],
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (BuildContext context, VideoPlayerValue value, Widget? _) {
        final Duration duration = value.duration;
        final Duration position = value.position;
        final bool ended = value.isCompleted ||
            (duration > Duration.zero && position >= duration);
        return ViewerVideoControls(
          position: position,
          duration: duration,
          playing: value.isPlaying,
          ended: ended,
          muted: _muted,
          speed: _speed,
          onPlayPause: () => _togglePlay(ended),
          onSeek: (Duration to) => controller.seekTo(to),
          onSkip: (int seconds) {
            final Duration target = position + Duration(seconds: seconds);
            final Duration clamped = target < Duration.zero
                ? Duration.zero
                : (duration > Duration.zero && target > duration ? duration : target);
            controller.seekTo(clamped);
          },
          onMute: () {
            setState(() => _muted = !_muted);
            controller.setVolume(_muted ? 0 : 1);
          },
          onSpeed: () {
            final double next = _speed == 1
                ? 1.5
                : (_speed == 1.5 ? 2 : 1);
            setState(() => _speed = next);
            controller.setPlaybackSpeed(next);
          },
          onReplay: () async {
            await controller.seekTo(Duration.zero);
            await controller.play();
          },
          onDismiss: widget.onDismiss,
          child: Center(
            child: AspectRatio(
              aspectRatio: value.aspectRatio == 0 ? 16 / 9 : value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          ),
        );
      },
    );
  }

  void _togglePlay(bool ended) {
    final VideoPlayerController? controller = _controller;
    if (controller == null) return;
    if (ended) {
      unawaited(controller.seekTo(Duration.zero));
      unawaited(controller.play());
      return;
    }
    if (controller.value.isPlaying) {
      unawaited(controller.pause());
    } else {
      unawaited(controller.play());
    }
  }
}
