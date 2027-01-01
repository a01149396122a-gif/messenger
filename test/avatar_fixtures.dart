import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:messenger/data/avatar_store.dart';
import 'package:messenger/data/media_cache.dart';

/// صور حقيقية للاختبارات واللقطات.
///
/// الصور دي صور أشخاص (Random User، مجانية الاستخدام) وموجودة في
/// `test/assets/avatars/` — عشان اللقطات تطلع فيها صور فعلية زي التطبيق
/// الحقيقي، مش دوائر حروف.
const String avatarsDir = 'test/assets/avatars';

/// مسارات صور جاهزة (نفس شكل مسار التخزين: `avatar/<uid>/<file>`).
const String avatarMan1 = 'avatar/11111111-1111-1111-1111-111111111111/man1.png';
const String avatarWoman1 = 'avatar/22222222-2222-2222-2222-222222222222/woman1.png';
const String avatarMan2 = 'avatar/33333333-3333-3333-3333-333333333333/man2.png';
const String avatarWoman2 = 'avatar/44444444-4444-4444-4444-444444444444/woman2.png';
const String avatarMan3 = 'avatar/55555555-5555-5555-5555-555555555555/man3.png';
const String avatarWoman3 = 'avatar/66666666-6666-6666-6666-666666666666/woman3.png';

/// صورة جروب (اتنين جنب بعض) للقطات صورة الجروب.
const String groupPhotoPath = 'chat/g1/uid/group.png';

const List<String> allAvatarPaths = <String>[
  avatarMan1,
  avatarWoman1,
  avatarMan2,
  avatarWoman2,
  avatarMan3,
  avatarWoman3,
  groupPhotoPath,
];

File avatarFile(String storagePath) =>
    File('$avatarsDir/${storagePath.split('/').last}');

/// بيخلّي [MediaCache] يقرا من ملفات الاختبار بدل الشبكة.
void useLocalAvatarFiles() {
  MediaCache.debugResolver = (String path, String? bucketId) async {
    final file = avatarFile(path);
    return file.existsSync() ? file : null;
  };
}

/// بيمسح الحالة اللي الاختبار سابها (بين اختبار واختبار).
void resetAvatars() {
  MediaCache.debugResolver = null;
  AvatarStore.instance.stop();
}

/// بيحمّل الصور في كاش الصور بتاع فلاتر، فالصورة بتترسم في أول إطار
/// (اختبار الودجت مفيهوش شبكة ولا وقت حقيقي لفك الترميز).
Future<void> preloadAvatarImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final path in allAvatarPaths) {
      final file = avatarFile(path);
      if (!file.existsSync()) continue;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final provider = FileImage(file);
      PaintingBinding.instance.imageCache.putIfAbsent(
        provider,
        () => OneFrameImageStreamCompleter(
          Future<ImageInfo>.value(ImageInfo(image: frame.image)),
        ),
      );
    }
  });
}
