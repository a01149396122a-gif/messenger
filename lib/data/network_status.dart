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
  NetworkStatus._();

  static final NetworkStatus instance = NetworkStatus._();

  /// آخر حالة معروفة. الويب بيبدأ من `navigator.onLine`، والباقي true.
  final ValueNotifier<bool> online = ValueNotifier<bool>(true);

  final StreamController<bool> _changes = StreamController<bool>.broadcast();

  /// بيبعت true لما الشبكة ترجع و false لما تقطع.
  Stream<bool> get changes => _changes.stream;

  bool get isOnline => online.value;

  bool _started = false;

  /// آمن إنه يتنادى أكتر من مرة (كل شاشة بتستدعيه في initState).
  void start() {
    if (_started) return;
    _started = true;
    impl.start(_apply);
  }

  void _apply(bool value) {
    if (online.value == value) return;
    online.value = value;
    _changes.add(value);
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
