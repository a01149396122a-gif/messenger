import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/theme/arabic_material_localizations.dart';

/// حارس: نصوص Material اللي بتظهر لوحدها في التطبيق كلها عربي.
///
/// المستخدم بيشوف النصوص دي من غير ما الشاشة تكتبها: قائمة النسخ واللصق
/// (دوسة طويلة على أي نص)، أزرار الحوارات الافتراضية، تلميحات أزرار
/// النظام، وسطر «جاري التحديث». أي واحدة فيهم بالإنجليزي = تسريب في واجهة
/// عربية.
void main() {
  const ArabicMaterialLocalizations l10n = ArabicMaterialLocalizations();
  final RegExp hasArabic = RegExp(r'[\u0600-\u06FF]');
  final RegExp hasLatinLetter = RegExp('[A-Za-z]');

  final Map<String, String> samples = <String, String>{
    'backButtonTooltip': l10n.backButtonTooltip,
    'closeButtonTooltip': l10n.closeButtonTooltip,
    'closeButtonLabel': l10n.closeButtonLabel,
    'modalBarrierDismissLabel': l10n.modalBarrierDismissLabel,
    'cancelButtonLabel': l10n.cancelButtonLabel,
    'okButtonLabel': l10n.okButtonLabel,
    'doneButtonLabel': l10n.doneButtonLabel,
    'deleteButtonTooltip': l10n.deleteButtonTooltip,
    'moreButtonTooltip': l10n.moreButtonTooltip,
    'popupMenuLabel': l10n.popupMenuLabel,
    'showMenuTooltip': l10n.showMenuTooltip,
    'openAppDrawerTooltip': l10n.openAppDrawerTooltip,
    'searchFieldLabel': l10n.searchFieldLabel,
    'nextMonthTooltip': l10n.nextMonthTooltip,
    'previousMonthTooltip': l10n.previousMonthTooltip,
    'cutButtonLabel': l10n.cutButtonLabel,
    'copyButtonLabel': l10n.copyButtonLabel,
    'pasteButtonLabel': l10n.pasteButtonLabel,
    'selectAllButtonLabel': l10n.selectAllButtonLabel,
    'refreshIndicatorSemanticLabel': l10n.refreshIndicatorSemanticLabel,
    'dialogLabel': l10n.dialogLabel,
    'alertDialogLabel': l10n.alertDialogLabel,
    'scrimLabel': l10n.scrimLabel,
  };

  test('كل نص مكتوب عربي من غير حروف لاتينية', () {
    samples.forEach((String name, String value) {
      expect(hasArabic.hasMatch(value), isTrue,
          reason: '$name = «$value» مش عربي');
      expect(hasLatinLetter.hasMatch(value), isFalse,
          reason: '$name = «$value» فيه حروف لاتينية');
    });
  });

  test('قائمة النسخ واللصق عربي', () {
    expect(l10n.cutButtonLabel, 'قص');
    expect(l10n.copyButtonLabel, 'نسخ');
    expect(l10n.pasteButtonLabel, 'لصق');
    expect(l10n.selectAllButtonLabel, 'تحديد الكل');
  });

  test('أرقام العدّادات عربية-هندية', () {
    expect(l10n.keyboardKeyLabel(12), contains('١٢'));
    expect(l10n.selectedRowCountTitle(3), contains('٣'));
    expect(
      RegExp('[0-9]').hasMatch(l10n.keyboardKeyLabel(12)),
      isFalse,
      reason: 'عدّاد المفاتيح لازم يكون بأرقام عربية-هندية',
    );
  });
}
