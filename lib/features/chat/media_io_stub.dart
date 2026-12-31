/// نسخة غير-ويب: الحفظ والمشاركة محتاجين بلاجن، وبترجّع false عشان الشاشة
/// تقول للمستخدم السبب بدل ما الزرار يبقى ميّت بصمت.
Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) async =>
    false;

/// غير الويب: مفيش نافذة لمسة تتقفل، فمفيش تجهيز مسبق.
Future<void> prefetchShareBytes(String? url) async {}

Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) async =>
    false;

Future<bool> shareText(String text) async => false;

/// غير الويب: نفس سلوك `shareMedia` — false، والشاشة بتقول السبب.
Future<bool> shareMediaMultiple({
  required List<String> paths,
  required List<String> urls,
  required List<String> fileNames,
  String? text,
}) async =>
    false;


/// غير الويب: مفيش تاب جديد. الزرار مش بيظهر أصلًا (شوف media_viewer).
Future<bool> openMediaInNewTab(String url) async => false;
