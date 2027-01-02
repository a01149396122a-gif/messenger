/// نسخة الويب (ومنصات من غير `dart:io`) من مخزن كاش اللينكات.
///
/// مفيش قرص في المتصفح بنفس المعنى، والكاش في الرام كفاية: التنقّل بين
/// الشاشات في نفس الجلسة مش بيعيد التحميل، وإعادة تحميل الصفحة بتبدأ من
/// جديد زي ما كانت.
library;

Future<String?> readSignedUrlStore(String storeId) async => null;

Future<void> writeSignedUrlStore(String storeId, String data) async {
  // مفيش مكان نكتب فيه: الكاش في الرام بس.
}

Future<void> clearSignedUrlStore(String storeId) async {
  // مفيش ملف يتشال.
}
