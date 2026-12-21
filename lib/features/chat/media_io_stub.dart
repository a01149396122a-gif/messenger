/// نسخة غير-ويب: الحفظ والمشاركة محتاجين بلاجن، وبترجّع false عشان الشاشة
/// تقول للمستخدم السبب بدل ما الزرار يبقى ميّت بصمت.
Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) async =>
    false;

Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) async =>
    false;

Future<bool> shareText(String text) async => false;
