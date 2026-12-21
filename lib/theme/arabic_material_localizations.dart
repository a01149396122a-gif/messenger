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

  // كل النصوص دي كانت بتطلع إنجليزي جوه واجهة عربية: قوائم منبثقة،
  // أزرار إغلاق، تلميحات الهوفر على الويب.
  @override
  String get closeButtonTooltip => 'إغلاق';

  @override
  String get closeButtonLabel => 'إغلاق';

  @override
  String get modalBarrierDismissLabel => 'إغلاق';

  @override
  String get cancelButtonLabel => 'إلغاء';

  @override
  String get okButtonLabel => 'تمام';

  @override
  String get doneButtonLabel => 'تم';

  @override
  String get deleteButtonTooltip => 'حذف';

  @override
  String get moreButtonTooltip => 'المزيد';

  @override
  String get popupMenuLabel => 'قائمة الخيارات';

  @override
  String get showMenuTooltip => 'القائمة';

  @override
  String get openAppDrawerTooltip => 'القائمة';

  @override
  String get searchFieldLabel => 'بحث';

  @override
  String get nextMonthTooltip => 'الشهر الجاي';

  @override
  String get previousMonthTooltip => 'الشهر اللي فات';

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
