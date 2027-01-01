import 'package:flutter/foundation.dart';

import 'keyboard_inset_stub.dart'
    if (dart.library.js_interop) 'keyboard_inset_web.dart' as impl;

/// مسافة الكيبورد اللي الشيتات لازم تطلع فوقها.
///
/// على أندرويد وiOS الأصلي، Flutter بيبلّغ بارتفاع الكيبورد في
/// `MediaQuery.viewInsets.bottom`، والشيت بيقدر يستخدمها على طول.
///
/// على **الويب** الرقم ده بيفضل صفر: المتصفح مابيبعتش ارتفاع كيبورد، هو
/// بيصغّر `visualViewport` بس. فلو الشيت اعتمد على `viewInsets` لوحده،
/// الكيبورد بيغطي الشيت والحقل اللي عليه التركيز بس هو اللي بيفضل باين —
/// وده اللي بيحصل في كروم أندرويد.
///
/// الحل: بنحسب الفرق بين ارتفاع النافذة وارتفاع الـvisual viewport (مع
/// `offsetTop` بتاعه)، ونحطّه هنا. الشيت بياخد الأكبر بين الرقمين.
class KeyboardInset {
  KeyboardInset._();

  /// آخر مسافة مقيسة بالبكسل المنطقي. صفر معناها مفيش كيبورد.
  static final ValueNotifier<double> value = ValueNotifier<double>(0);

  static bool _started = false;

  /// بيتنادى مرة واحدة عند بدء التطبيق.
  static void start() {
    if (_started) return;
    _started = true;
    impl.startWatch((double inset) {
      final double safe = inset > 0 ? inset : 0;
      if (value.value != safe) value.value = safe;
    });
  }

  /// للاختبارات: إعادة الحالة لأولها.
  @visibleForTesting
  static void resetForTest() {
    _started = false;
    value.value = 0;
  }

  /// الحساب الصافي: قد إيه من النافذة مغطّى فعليًا.
  ///
  /// `innerHeight` ارتفاع النافذة، و`visualHeight` ارتفاع الجزء المرئي
  /// فعلًا، و`offsetTop` إزاحة الجزء المرئي (بيفرق لما المتصفح بيسحب
  /// الصفحة مع فتح الكيبورد).
  @visibleForTesting
  static double compute({
    required double innerHeight,
    required double visualHeight,
    required double offsetTop,
  }) {
    final double hidden = innerHeight - visualHeight - offsetTop;
    return hidden > 0 ? hidden : 0;
  }
}
