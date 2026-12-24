import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

import '../../data/auth_service.dart';
import '../../data/avatar_service.dart';
import '../../data/avatar_store.dart';
import '../../data/chat_repository.dart';
import '../../data/media_service.dart';
import '../../data/permission_service.dart';
import '../../design/app_motion.dart';
import '../permissions/permission_prompt.dart';
import '../profile/avatar_crop_screen.dart';

/// صورة المجموعة: اختيار + قص + ضغط + رفع، في مكان واحد.
///
/// كان المنطق ده مكتوب جوّه شاشة المحادثة (`_changeGroupPhoto`)، وشاشة
/// معلومات المجموعة بتعرض الصورة من غير أي وسيلة لتغييرها، وخطوة الصورة
/// في إنشاء المجموعة ما كانتش موجودة أصلًا. الحاجة الواحدة اللي بتتكرر
/// في التلاتة هي السلسلة دي، فبقت هنا بدل ما تتنسخ تلات مرات وتفترق.
///
/// المسار نفسه اللي بترفع عليه صور الشات: `chat-media/<chat_id>/<uid>/<file>`
/// — والمسار بس هو اللي بيتحفظ على المحادثة (`chats.photo_url`).
abstract final class GroupPhoto {
  /// خطّاف للاختبارات: اختيار الصورة بيفتح المعرض (بلجن أصلي مش موجود
  /// في اختبارات الودجت)، فبنستبدله بالبايتس على طول.
  static Future<Uint8List?> Function(BuildContext context)? debugPicker;

  /// خطّاف للاختبارات: الرفع بيكلّم الشبكة، فبنستبدله بمسار ثابت.
  static Future<String> Function({
    required String chatId,
    required String uid,
    required Uint8List jpeg,
  })? debugUpload;

  /// بتفتح المعرض، بتقص مربع، وبترجّع JPEG مضغوط جاهز للرفع.
  /// `null` = المستخدم قفل المعرض أو القص.
  static Future<Uint8List?> pick(BuildContext context) async {
    final hook = debugPicker;
    if (hook != null) return hook(context);

    await askForPermission(context, AppPermission.photos);
    if (!context.mounted) return null;
    PickedMedia? picked;
    try {
      picked = await MediaService.instance.pickImage();
    } on ImageFormatUnsupported catch (e) {
      _toast(context, e.message);
      return null;
    } catch (_) {
      _toast(context, 'مش قادر أفتح المعرض');
      return null;
    }
    if (picked == null || !context.mounted) return null;
    final raw = await picked.file.readAsBytes();
    if (!context.mounted) return null;
    final cropped = await Navigator.of(context).push<Uint8List>(
      appVerticalPageRoute<Uint8List>(
        (_) => AvatarCropScreen(bytes: raw, title: 'صورة المجموعة'),
      ),
    );
    if (cropped == null) return null;
    try {
      return await AvatarService.instance.compress(cropped);
    } on AvatarRejected catch (e) {
      _toast(context, e.message);
      return null;
    }
  }

  /// بترفع الصورة وبتحفظ مسارها على المجموعة، وبترجّع المسار.
  static Future<String> upload({
    required ChatRepository repository,
    required String chatId,
    required String uid,
    required Uint8List jpeg,
  }) async {
    final hook = debugUpload;
    if (hook != null) {
      final path = await hook(chatId: chatId, uid: uid, jpeg: jpeg);
      await repository.setChatPhoto(chatId: chatId, path: path);
      AvatarStore.instance.setChat(chatId, path);
      return path;
    }

    final stamp = DateTime.now().millisecondsSinceEpoch;
    final dir = await getTemporaryDirectory();
    final tmp = File('${dir.path}/group_$stamp.jpg');
    await tmp.writeAsBytes(jpeg, flush: true);
    final path = await MediaService.instance.upload(
      chatId: chatId,
      uid: uid,
      media: PickedMedia(
        file: tmp,
        name: 'group_$stamp.jpg',
        mime: 'image/jpeg',
        size: jpeg.length,
        isImage: true,
      ),
    );
    await repository.setChatPhoto(chatId: chatId, path: path);
    // المتجر بيحدّث صورة المجموعة في كل مكان ظاهر (القايمة/الهيدر/المعلومات).
    AvatarStore.instance.setChat(chatId, path);
    return path;
  }

  /// رسالة الخطأ العربية لسلسلة الصورة.
  static String errorText(Object error) => AuthService.arabicError(error);

  static void _toast(BuildContext context, String text) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }
}
