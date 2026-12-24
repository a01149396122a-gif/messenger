import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../../data/media_cache.dart';
import '../../data/models/message.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'media_io_stub.dart'
    if (dart.library.html) 'media_io_web.dart'
    if (dart.library.io) 'media_io_android.dart' as media_io;
import '../../design/numerals.dart';
import 'sticker_editor_screen.dart';

/// أقصى عرض لفك ترميز الصورة في العارض (التكبير محتاج أكتر من المعاينة).
const int viewerDecodeWidth = 4096;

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
class MediaViewer extends StatefulWidget {
  const MediaViewer({
    super.key,
    required this.items,
    this.initialIndex = 0,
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
enum _ViewerAction { edit, share, forward, star, viewInChat, createSticker, delete }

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

  void _warmThumbUrls() {
    if (!kIsWeb || widget.resolveUrl == null) return;
    for (var i = 0; i < widget.items.length; i++) {
      final thumb = widget.items[i].thumbPath;
      if (thumb == null || thumb.isEmpty) continue;
      unawaited(widget.resolveUrl!(thumb).then((url) {
        _queueResolvedUrl(i, url, thumb: true);
      }));
    }
  }

  void _warmUrls() {
    if (!kIsWeb || widget.resolveUrl == null) return;
    for (var i = 0; i < widget.items.length; i++) {
      final path = widget.items[i].path;
      unawaited(widget.resolveUrl!(path).then((url) {
        _queueResolvedUrl(i, url, thumb: false);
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

  Future<void> _save() async {
    final item = _current;
    final fileName = _fileNameFor(item.path);
    if (kIsWeb) {
      var url = _urls[_safeIndex];
      if ((url == null || url.isEmpty) && widget.resolveUrl != null) {
        // ممكن اللينك الموقّع ما يكونش اتحلّ لسه — بنجيبه قبل الحفظ.
        url = await widget.resolveUrl!(item.path);
        if (mounted && url != null) setState(() => _urls[_safeIndex] = url);
      }
      final ok = await media_io.saveMediaToDevice(
        url: url,
        filePath: null,
        fileName: fileName,
      );
      if (!mounted || ok) return;
      _toast('مش قادر أنزّل الصورة — جرّب تفتحها في تاب جديد');
      return;
    }
    final file = await _fileFor(item.path);
    if (!mounted) return;
    if (file == null) {
      _toast('مش قادر أجهّز الصورة — اتأكد إنها اتحمّلت وجرّب تاني');
      return;
    }
    final handler = widget.onSave;
    final ok = handler != null
        ? await handler(file, fileName)
        : await media_io.saveMediaToDevice(
            url: null,
            filePath: file.path,
            fileName: fileName,
          );
    if (!mounted || ok) return;
    _toast('مش قادر أحفظ الصورة في المعرض');
  }

  Future<void> _share() async {
    final item = _current;
    final fileName = _fileNameFor(item.path);
    if (kIsWeb) {
      final url = _urls[_safeIndex];
      final ok = await media_io.shareMedia(
        url: url,
        filePath: null,
        fileName: fileName,
      );
      if (!mounted || ok) return;
      _toast('المتصفح ده مش بيدعم المشاركة');
      return;
    }
    final file = await _fileFor(item.path);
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

  /// اسم الملف اللي بيتعرض في شيت المشاركة وفي المعرض.
  String _fileNameFor(String path) {
    final raw = path.split('/').last;
    if (raw.contains('.')) return raw;
    return '$raw.jpg';
  }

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
      body: Opacity(
        opacity: 1 - _kCanvasFade * _dragProgress,
        child: Container(
          color: c.mediaCanvas,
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
                  onPageChanged: (i) => setState(
                    () => _index = i.clamp(0, widget.items.length - 1),
                  ),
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
                      onPointerDown: (event) => _onPointerDown(
                        index,
                        event.position,
                        MediaQuery.of(context),
                      ),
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
    return PopupMenuButton<_ViewerAction>(
      tooltip: 'خيارات',
      icon: Icon(Icons.more_vert, color: c.onMedia),
      color: c.surface,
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
    if (!mounted || !changed) return;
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
              if (canReply) Expanded(child: _replyPill(context)),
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

  Widget _replyPill(BuildContext context) {
    final c = context.colors;
    return Material(
      color: Colors.transparent,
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
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: c.card,
            borderRadius: BorderRadius.circular(Radii.r24),
          ),
          child: Text('رد', style: _mediaText(context)),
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

  /// المسارات اللي فيه لها سلسلة عدّ شغالة (سلسلة واحدة لكل مسار).
  final Set<String> _waitChains = <String>{};
  final Map<String, Duration> _waitStartedAt = <String, Duration>{};

  /// مهلة انتظار الصورة — زمن حقيقي مش عدد فريمات.
  static const Duration _resolveTimeout =
      Duration(seconds: 20); // design-lint: ok (مهلة شبكة، مش حركة)

  /// سبينر التحميل بسقف زمني، من غير أي Timer.
  ///
  /// ليه مش `Future.timeout`؟ لأنها بتعمل Timer جوّاه، والTimer بيفضل معلّق
  /// لو الشاشة اتقفلت قبل ما التحميل يخلص (وده اللي ضرب `!timersPending`).
  /// وليه مش عدّ فريمات؟ لأن عدد الفريمات بيتغير مع معدل الشاشة (١٢٠ هرتز
  /// يعني نص المهلة). بنقيس زمن الفريمات نفسه من `currentSystemFrameTimeStamp`
  /// — ده زمن حقيقي على الجهاز، وفي الاختبارات بيتقدّم مع كل pump، فالسقف
  /// ٢٠ ثانية في الحالتين.
  Widget _waiting(BuildContext context, String path) {
    if (_gaveUpPaths.contains(path)) return _broken(context);
    final binding = WidgetsBinding.instance;
    if (_waitChains.add(path)) {
      _waitStartedAt[path] = binding.currentSystemFrameTimeStamp;
      void step() {
        if (!mounted || _gaveUpPaths.contains(path)) return;
        final started = _waitStartedAt[path];
        if (started == null) return;
        if (binding.currentSystemFrameTimeStamp - started >= _resolveTimeout) {
          setState(() => _gaveUpPaths.add(path));
          return;
        }
        binding.addPostFrameCallback((_) => step());
      }

      binding.addPostFrameCallback((_) => step());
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
            'الصورة مش متاحة',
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

