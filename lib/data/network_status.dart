import 'dart:async';

import 'package:flutter/foundation.dart';

import 'network_status_stub.dart'
    if (dart.library.js_interop) 'network_status_web.dart' as impl;

/// حالة الشبكة كما يشوفها الجهاز/المتصفح.
///
/// ليه ده موجود: طابور الإرسال كان بيتفرّغ بس عند فتح الشات أو رجوع
/// التطبيق من الخلفية. لو النت قطع وانت جوّه المحادثة، الرسالة بتفضل
/// مستنية من غير ما حد يحاول يبعتها لحد ما تقفل الشات وتفتحه تاني.
///
/// على الويب بنقرا `navigator.onLine` وبنسمع `online`/`offline` من
/// المتصفح نفسه. على الموبايل مفيش إشارة نظام بنعتمد عليها هنا (مش
/// عايزين بلجن جديد)، فبنسيب القيمة true والطابور بيعتمد على المحاولات
/// الدورية.
class NetworkStatus {
  static final NetworkStatus instance = NetworkStatus._();

  NetworkStatus._() {
    // المؤقت بيعيش طول ما فيه حد سامع للحالة (التطبيق نفسه). لما آخر
    // مستمع يمشي — شاشة اتقفلت، أو التطبيق خرج — بيتشال: مفيش مؤقت شغال
    // من غير مستهلك، ومفيش مؤقت معلّق بعد ما الشجرة تتقفل.
    _changes.onCancel = () {
      _latch?.cancel();
      _latch = null;
    };
  }

  /// آخر حالة معروفة. الويب بيبدأ من `navigator.onLine`، والباقي true.
  final ValueNotifier<bool> online = ValueNotifier<bool>(true);

  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  /// بيبعت true لما الشبكة ترجع و false لما تقطع.
  Stream<bool> get changes => _changes.stream;

  bool get isOnline => online.value;

  bool _started = false;

  /// الفحص اللي بيأكد الحالة: طلب HEAD خفيف على السيرفر (موبايل) أو قراءة
  /// `navigator.onLine` تاني (ويب).
  ///
  /// ليه محتاجينه أصلًا: مفيش حالة «أوفلاين» بتفضل صح لوحدها. حدث
  /// `offline` ممكن ييجي والمتصفح ما يبعتش `online` بعدها، والسوكيت ممكن
  /// يقع والنت شغال — ومن غير فحص الحالة تفضل أوفلاين للأبد، والطابور
  /// ما بيتفرّغش والرسايل المستنية بتقعد مكانها.
  Future<bool> Function()? _probe;

  /// مؤقت إعادة الفحص وأنا أوفلاين (١٥ ثانية).
  Timer? _latch;

  bool _probing = false;

  /// كل قد إيه بنعيد الفحص طول ما إحنا أوفلاين.
  static const Duration latchEvery =
      Duration(seconds: 15); // design-lint: ok (مهلة شبكة، مش حركة)

  /// آمن إنه يتنادى أكتر من مرة (كل شاشة بتستدعيه في initState).
  void start() {
    if (_started) return;
    _started = true;
    impl.start(_apply, () => unawaited(probeNow()));
    registerProbe(impl.probe);
  }

  /// بيسجّل الفحص. آخر تسجيل هو اللي بيشتغل.
  void registerProbe(Future<bool> Function() probe) => _probe = probe;

  /// بيفحص الحالة دلوقتي ويطبّق النتيجة.
  ///
  /// بيتنادى: عند رجوع التطبيق للمقدمة، عند رجوع تاب الويب للظهور، وكل
  /// [latchEvery] طول ما إحنا أوفلاين. الفحص الواحد مش بيتزاحم مع نفسه —
  /// إشارتين ورا بعض بيعملوا فحص واحد.
  Future<void> probeNow() async {
    final probe = _probe;
    if (probe == null || _probing) return;
    _probing = true;
    try {
      final ok = await probe();
      _apply(ok);
    } finally {
      _probing = false;
    }
  }

  void _apply(bool value) {
    // أوفلاين = فيه فحص مجدول؛ أونلاين = مفيش داعي ليه.
    if (value) {
      _latch?.cancel();
      _latch = null;
    } else if (_latch == null && _probe != null) {
      _latch = Timer(latchEvery, () {
        _latch = null;
        unawaited(probeNow());
      });
    }
    if (online.value == value) return;
    online.value = value;
    _changes.add(value);
  }

  /// للاختبارات: بيوقف المؤقت.
  @visibleForTesting
  void debugStopLatch() {
    _latch?.cancel();
    _latch = null;
  }

  /// للاختبارات: بنقلّد حدث الشبكة من غير متصفح.
  @visibleForTesting
  void debugSetOnline(bool value) => _apply(value);

  /// حالة الشبكة من مصدر غير المتصفح (سوكيت الريل تايم + فحص خفيف).
  ///
  /// على الموبايل مفيش حدث نظام بنعتمد عليه، فالسوكيت هو اللي بيقول
  /// إن الاتصال وقع، والفحص الخفيف بيأكد إن النت قاطع فعلًا (مش بس
  /// الوب سوكت) قبل ما نعلن «مفيش نت» أو نحجز رسايل في الطابور.
  void reportLink({required bool online}) => _apply(online);
}
