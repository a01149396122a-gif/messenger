import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';

/// أندرويد: الحفظ في المعرض والمشاركة عبر شيت النظام.
///
/// الجزء اللي محتاج سياق أندرويد (MediaStore للحفظ، وFileProvider + Intent
/// للمشاركة) في `MediaIo.kt` جوه التطبيق، وDart بينده عليه من القناة دي.
class AndroidMediaIo {
  AndroidMediaIo({MethodChannel channel = const MethodChannel(channelName)})
      : _channel = channel;

  static const String channelName = 'messenger/media_io';

  /// الاختبارات بتشتغل على لينكس، فبنسمح لها تتخطى فحص النظام من غير ما
  /// تغيّر أي حاجة في الإنتاج.
  @visibleForTesting
  static bool debugForceAndroid = false;

  static bool get _supported => Platform.isAndroid || debugForceAndroid;

  final MethodChannel _channel;

  Future<bool> save({required String? path, required String fileName}) async {
    final file = path;
    if (!_supported || file == null || file.isEmpty) return false;
    return _call('saveMedia', <String, Object?>{
      'path': file,
      'name': fileName,
      'mime': mimeTypeFor(fileName),
    });
  }

  Future<bool> share({
    required String? path,
    required String fileName,
    String? text,
  }) async {
    final file = path;
    if (!_supported || file == null || file.isEmpty) return false;
    return _call('shareMedia', <String, Object?>{
      'path': file,
      'name': fileName,
      'mime': mimeTypeFor(fileName),
      'text': text,
    });
  }

  /// مشاركة أكتر من ملف. القناة نفسها لازم تكون عندها `shareMediaMultiple`
  /// (Kotlin). لو مش موجودة، `_call` بترجّع false واللي بينادي بيرجع للمسار
  /// القديم ومعاه رسالة.
  Future<bool> shareMultiple({
    required List<String> paths,
    required List<String> names,
    String? text,
  }) async {
    if (!_supported || paths.length < 2) return false;
    return _call('shareMediaMultiple', <String, Object?>{
      'paths': paths,
      'names': names,
      'text': text,
    });
  }

  Future<bool> shareText(String text) async {
    final body = text.trim();
    if (!_supported || body.isEmpty) return false;
    return _call('shareText', <String, Object?>{'text': body});
  }

  Future<bool> _call(String method, Map<String, Object?> args) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, args);
      return ok ?? false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}

final AndroidMediaIo _android = AndroidMediaIo();

/// امتداد الملف ← نوعه. أندرويد بيستخدم النوع عشان يعرض الملف في المعرض،
/// وشيت المشاركة بيقترح التطبيقات على أساسه.
String mimeTypeFor(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final ext = dot < 0 ? '' : fileName.substring(dot + 1).toLowerCase();
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'gif':
      return 'image/gif';
    case 'heic':
      return 'image/heic';
    case 'mp4':
      return 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case 'm4a':
      return 'audio/mp4';
    case 'mp3':
      return 'audio/mpeg';
    case 'ogg':
    case 'opus':
      return 'audio/ogg';
    case 'pdf':
      return 'application/pdf';
    case 'txt':
      return 'text/plain';
  }
  return 'application/octet-stream';
}

/// نفس التوقيع اللي العارض بينده بيه على كل النسخ (ويب/موبايل/ستَب).
Future<bool> saveMediaToDevice({
  required String? url,
  required String? filePath,
  required String fileName,
}) =>
    _android.save(path: filePath, fileName: fileName);

/// غير الويب: مفيش نافذة لمسة تتقفل، فمفيش تجهيز مسبق.
Future<void> prefetchShareBytes(String? url) async {}

Future<bool> shareMedia({
  required String? url,
  required String? filePath,
  required String fileName,
  String? text,
}) =>
    _android.share(path: filePath, fileName: fileName, text: text);


/// مشاركة أكتر من ملف. لو القناة ما عندهاش `shareMediaMultiple` (نسخة
/// APK قديمة أو Kotlin مش متصرّف) بترجّع `false` — واللي بينادي بيرجع
/// للمسار القديم (ملف واحد) ومعاه رسالة واضحة، مش بيسيب المستخدم في نص
/// الطريق.
Future<bool> shareMediaMultiple({
  required List<String> paths,
  required List<String> urls,
  required List<String> fileNames,
  String? text,
}) async {
  if (paths.isEmpty) return false;
  if (paths.length < 2) {
    // عنصر واحد: نفس المسار القديم بالحرف.
    return shareMedia(
      url: null,
      filePath: paths.first,
      fileName: fileNames.first,
      text: text,
    );
  }
  return _android.shareMultiple(paths: paths, names: fileNames, text: text);
}

Future<bool> shareText(String text) => _android.shareText(text);


/// غير الويب: مفيش تاب جديد. العنصر ما بيظهرش على الموبايل.
Future<bool> openMediaInNewTab(String url) async => false;
