import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// مخزن كاش اللينكات الموقّعة على القرص.
///
/// ليه على القرص؟ المستخدم بيقفل التطبيق ويفتحه تاني كتير، وكل فتح كان
/// معناه توقيع جديد لكل صورة ظاهرة. اللينك صالح ٩٠٠ ثانية، فالملف ده
/// بيوفّر التوقيع ده لو التطبيق رجع في نفس الربع ساعة.
///
/// الملف مش سر: لينكات موقّعة بتموت لوحدها، ومفيش فيه أي توكن حساب. وبرضه
/// بيتشال مع تغيير الحساب (`SignedUrlCache.clear`).

Future<File> _storeFile(String storeId) async {
  final Directory base = await getApplicationSupportDirectory();
  final Directory dir = Directory('${base.path}/media_url_cache');
  if (!await dir.exists()) await dir.create(recursive: true);
  return File('${dir.path}/signed_urls_$storeId.json');
}

Future<String?> readSignedUrlStore(String storeId) async {
  try {
    final File file = await _storeFile(storeId);
    if (!await file.exists()) return null;
    return await file.readAsString();
  } catch (_) {
    // مسار مش متاح أو ملف مش مقروء: الكاش في الرام بيكفي.
    return null;
  }
}

Future<void> writeSignedUrlStore(String storeId, String data) async {
  try {
    final File file = await _storeFile(storeId);
    // كتابة على ملف مؤقت وبعدها rename: الكتابة اللي بتتقطع في النص ما
    // تسيبش ملف نصه ناقص يتقرا في الجلسة الجاية.
    final File tmp = File('${file.path}.tmp');
    await tmp.writeAsString(data, flush: true);
    await tmp.rename(file.path);
  } catch (_) {
    // القرص مليان أو مقفول: بنكمّل بكاش الرام.
  }
}

Future<void> clearSignedUrlStore(String storeId) async {
  try {
    final File file = await _storeFile(storeId);
    if (await file.exists()) await file.delete();
  } catch (_) {
    // مفيش ملف يتشال.
  }
}
