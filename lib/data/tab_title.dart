/// عنوان التبويب على الويب: اسم التطبيق، وبعدد الرسايل اللي المستخدم
/// ما قراهاش. صفر = الاسم لوحده (زي واتساب ويب).
String tabTitleFor(int unread, {String appName = 'رسايل'}) =>
    unread <= 0 ? appName : '$appName ($unread)';
