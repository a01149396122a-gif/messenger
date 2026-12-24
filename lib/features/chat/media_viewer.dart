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
  // صح/غلط: true يعني الحالة اتغيّرت ونجمعة العارض تتحدّث. الأزرار
  // نفسها لسه مش موجودة — بتركب هنا لما الفريم يوصل، والكول-باكات دي
  // بتبقى جاهزة فمفيش أي منطق جديد يتكتب.
  final Future<bool> Function(ChatMessage message)? onStar;
  final Future<bool> Function(ChatMessage message)? onForward;
  final Future<bool> Function(ChatMessage message)? onDelete;

  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

/// صف ٣١: مقدار التصغير عند العتبة (1.0 → 0.85) وقد إيه المحتوى يبهت،
/// وسرعة الرمية اللي بتقفل من غير ما توصل العتبة.
const double _kDragScaleDrop = 0.15;
const double _kCanvasFade = 0.9;
const double _dismissFling = 700;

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
                                  child: _image(context, index, item),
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
      top: ChatHeaderMetrics.barHeight + spacing.sm,
      bottom: spacing.md * 2 + context.sizes.touchTargetMin + spacing.sm,
      start: spacing.sm,
      end: spacing.sm,
    );
  }

  Widget _topBar(BuildContext context) {
    final c = context.colors;
    return Container(
      constraints: const BoxConstraints(minHeight: ChatHeaderMetrics.barHeight),
      // فوق بس مش من أول بكسل: النص كان ملزوق في حد الشاشة وبيتقطع من
      // فوق (اسم المرسل والعداد)، فالهامش العلوي بيدّي مساحة للحروف.
      padding: EdgeInsetsDirectional.only(
        top: context.spacing.sm,
        start: context.spacing.sm,
        end: context.spacing.sm,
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
            tooltip: 'إغلاق',
            icon: Icon(Icons.close, color: c.onMedia),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                if (_current.senderName.isNotEmpty)
                  Text(
                    _current.senderName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.typography.chatTitle
                        .copyWith(color: c.onMedia),
                  ),
                if (widget.items.length > 1)
                  Text(
                    '${Ar.number(_safeIndex + 1)} من ${Ar.number(widget.items.length)}',
                    style: context.typography.meta
                        .copyWith(color: c.onMediaDim),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(BuildContext context) {
    final c = context.colors;
    return Container(
      // الشريط السفلي في الـAPK: `@id/footer` بخلفية `@color/0x7f0604e0`
      // = `#80111b21` — يعني لون سطح التطبيق بنص شفافية، مش أسود ٦٥٪.
      // وفيه فاصل سفلي ١٦dp (`@id/footer_padding_bottom`).
      padding: EdgeInsetsDirectional.only(
        start: context.spacing.lg,
        end: context.spacing.lg,
        top: context.spacing.md,
        bottom: Space.u16,
      ),
      color: c.surface.withValues(alpha: 0x80 / 255),
      // زرين بالنص: لو الخط كبير أو الشاشة ضيقة، النص بيتقص بدل ما الشريط
      // يطفح برّه الشاشة.
      child: Row(
        children: <Widget>[
          Expanded(
            child: TextButton.icon(
              onPressed: _save,
              icon: Icon(Icons.download_rounded, color: c.onMedia),
              label: Text(
                'حفظ على الجهاز',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _mediaText(context),
              ),
            ),
          ),
          Expanded(
            child: TextButton.icon(
              onPressed: _share,
              icon: Icon(Icons.ios_share_rounded, color: c.onMedia),
              label: Text(
                'مشاركة',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _mediaText(context),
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

