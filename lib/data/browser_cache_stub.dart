/// نسخة غير-ويب: مفيش كاش متصفح بره المتصفح.
///
/// موجودة عشان [MediaCache] يقدر يجمع الرقم ويمسح من غير ما يحتاج يعرف
/// هو شغّال فين.
Future<int> sizeBytes() async => 0;

Future<void> clear() async {}
