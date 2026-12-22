import '../design/app_design.dart';

/// عنوان التبويب على الويب: اسم التطبيق، وبعدد الرسايل اللي المستخدم
/// ما قراهاش. صفر = الاسم لوحده (زي واتساب ويب).
String tabTitleFor(int unread, {String? appName}) {
  final name = appName ?? appBranding.appName;
  return unread <= 0 ? name : '$name ($unread)';
}
