import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'media_service.dart';

/// ملفات بتيجي من المتصفح نفسه: لصق صورة بـCtrl+V، أو سحب ملف وإفلاته
/// على المحادثة. الموبايل مش محتاج ده (مفيش كيبورد ولا دراج)، فالمستمع
/// بيتركّب بس على الويب وفي شاشة المحادثة المفتوحة.
class WebFileIntake {
  WebFileIntake._();

  static final WebFileIntake instance = WebFileIntake._();

  final StreamController<PickedMedia> _files =
      StreamController<PickedMedia>.broadcast();

  Stream<PickedMedia> get files => _files.stream;

  bool _started = false;

  void start() {
    if (_started) return;
    _started = true;
    web.document.addEventListener(
      'paste',
      ((web.Event event) => _onPaste(event)).toJS,
    );
    // من غير preventDefault على dragover المتصفح بيفتح الملف بدل ما
    // يسلمه للتطبيق.
    web.document.addEventListener(
      'dragover',
      ((web.Event event) {
        if ((event as web.DragEvent).dataTransfer == null) return;
        event.preventDefault();
      }).toJS,
    );
    web.document.addEventListener(
      'drop',
      ((web.Event event) => _onDrop(event)).toJS,
    );
  }

  void _onPaste(web.Event event) {
    final clipboard = (event as web.ClipboardEvent).clipboardData;
    final items = clipboard?.items;
    if (items == null) return;
    final length = items.length;
    for (var i = 0; i < length; i++) {
      final item = items.item(i);
      if (item == null || item.kind != 'file') continue;
      final type = item.type;
      if (!type.startsWith('image/')) continue;
      final file = item.getAsFile();
      if (file == null) continue;
      // بناخد الصورة نفسها، مش اسم الملف كنص.
      event.preventDefault();
      unawaited(_emit(file, type));
    }
  }

  void _onDrop(web.Event event) {
    final transfer = (event as web.DragEvent).dataTransfer;
    if (transfer == null) return;
    event.preventDefault();
    final files = transfer.files;
    final length = files.length;
    for (var i = 0; i < length; i++) {
      final file = files.item(i);
      if (file == null) continue;
      unawaited(_emit(file, file.type));
    }
  }

  Future<void> _emit(web.File file, String type) async {
    try {
      final buffer = await file.arrayBuffer().toDart;
      final Uint8List bytes = buffer.toDart.asUint8List();
      if (bytes.isEmpty || _files.isClosed) return;
      final mime = type.isEmpty ? 'application/octet-stream' : type;
      final rawName = file.name.trim();
      _files.add(PickedMedia.fromBytes(
        bytes: bytes,
        name: rawName.isEmpty ? _fallbackName(mime) : rawName,
        mime: mime,
        isImage: mime.startsWith('image/'),
        isVideo: mime.startsWith('video/'),
      ));
    } catch (_) {
      // ملف مش مقروء أو المتصفح رفض: مش بنكسر الشات عشانه.
    }
  }

  String _fallbackName(String mime) {
    if (mime == 'image/png') return 'pasted.png';
    if (mime == 'image/jpeg') return 'pasted.jpg';
    if (mime == 'image/webp') return 'pasted.webp';
    if (mime.startsWith('image/')) return 'pasted.image';
    if (mime.startsWith('video/')) return 'dropped.mp4';
    return 'dropped.file';
  }
}
