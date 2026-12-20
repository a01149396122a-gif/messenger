import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// نفس نصوص Material الافتراضية، بس زر الرجوع بيتكلم عربي.
///
/// التطبيق كله عربي، لكن من غير delegate كان زر الرجوع الافتراضي بيعلن عن
/// نفسه لقارئ الشاشة بـ«Back» بالإنجليزي، بينما زر الرجوع في المحادثة
/// مكتوب «رجوع». التوحيد هنا بيغطي كل شاشة بتستخدم الـAppBar الافتراضي.
class ArabicMaterialLocalizations extends DefaultMaterialLocalizations {
  const ArabicMaterialLocalizations();

  @override
  String get backButtonTooltip => 'رجوع';

  static const LocalizationsDelegate<MaterialLocalizations> delegate =
      _ArabicMaterialDelegate();
}

class _ArabicMaterialDelegate
    extends LocalizationsDelegate<MaterialLocalizations> {
  const _ArabicMaterialDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<MaterialLocalizations> load(Locale locale) =>
      SynchronousFuture<MaterialLocalizations>(
        const ArabicMaterialLocalizations(),
      );

  @override
  bool shouldReload(_ArabicMaterialDelegate old) => false;
}
