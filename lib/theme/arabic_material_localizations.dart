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

  // قائمة النسخ/اللصق: أطول قائمة بيشوفها المستخدم في التطبيق (دوسة طويلة
  // على أي نص أو حقل)، وكانت كلها إنجليزي: Cut / Copy / Paste / Select all.
  @override
  String get cutButtonLabel => 'قص';

  @override
  String get copyButtonLabel => 'نسخ';

  @override
  String get pasteButtonLabel => 'لصق';

  @override
  String get selectAllButtonLabel => 'تحديد الكل';

  // عناصر إضافية بيعلنها النظام أو بتظهر في الحوارات.
  @override
  String get refreshIndicatorSemanticLabel => 'بيحدّث';

  @override
  String get dialogLabel => 'حوار';

  @override
  String get alertDialogLabel => 'تنبيه';

  @override
  String get scrimLabel => 'طبقة التعتيم';

  @override
  String keyboardKeyLabel(int keysPressed) =>
      'مفاتيح مضغوطة: ${_arabicDigits(keysPressed)}';

  @override
  String selectedRowCountTitle(int selectedRowCount) =>
      '${_arabicDigits(selectedRowCount)} عناصر محددة';

  static String _arabicDigits(int value) {
    const digits = '٠١٢٣٤٥٦٧٨٩';
    return value.toString().split('').map((d) {
      final n = int.tryParse(d);
      return n == null ? d : digits[n];
    }).join();
  }

  /// عدّاد الحروف في أي حقل عليه `maxLength`.
  ///
  /// Material بيقولها «43 characters remaining» بالإنجليزي، وكانت بتطلع
  /// كده جوه واجهة عربية بالكامل (اسم المجموعة، النبذة، اسم المستخدم).
  /// الصيغة هنا بتحترم الجمع العربي والأرقام العربية-هندية.
  @override
  String remainingTextFieldCharacterCount(int remaining) {
    if (remaining <= 0) return 'خلص الحد الأقصى';
    if (remaining == 1) return 'فاضل حرف واحد';
    if (remaining == 2) return 'فاضل حرفين';
    if (remaining <= 10) return 'فاضل ${_arabicDigits(remaining)} حروف';
    return 'فاضل ${_arabicDigits(remaining)} حرف';
  }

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
