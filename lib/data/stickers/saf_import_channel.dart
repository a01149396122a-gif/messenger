
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

import 'saf_import.dart';

/// نتيجة اختيار مجلد واتساب: ملفات المجلدين اللي بنقراهم بس، مع بيانات
/// كل ملف (حجم، أبعاد، بصمة، وبيانات الحزمة من الـEXIF).
class SafFolderListing {
  const SafFolderListing({
    required this.treeUri,
    required this.folderName,
    required this.files,
    this.message,
  });

  /// جذر المجلد اللي المستخدم اختاره (`content://…/tree/…`).
  final String treeUri;

  /// اسم المجلد زي ما المستخدم شافه في المنتقي.
  final String folderName;
  final List<SafStickerFile> files;

  /// رسالة عربية توضّح ليه المجلد فاضي أو ليه القراءة فشلت. null لو
  /// الاختيار نجح وفيه ملفات.
  final String? message;

  bool get isEmpty => files.isEmpty;

  factory SafFolderListing.fromMap(Map<Object?, Object?> map) {
    final rawFiles = map['files'];
    return SafFolderListing(
      treeUri: (map['treeUri'] ?? '').toString(),
      folderName: (map['folderName'] ?? '').toString().trim(),
      files: <SafStickerFile>[
        if (rawFiles is List)
          for (final item in rawFiles)
            if (item is Map) SafStickerFile.fromMap(Map<Object?, Object?>.from(item)),
      ],
      message: (map['message'] ?? '').toString().trim().isEmpty
          ? null
          : map['message'].toString().trim(),
    );
  }
}

/// القناة الأصلية لاستيراد مجلد واتساب.
///
/// كل النداءات بترجع null بدل ما ترمي لما المنصة مش موجودة (ويب، أو نسخة
/// أندرويد قديمة من غير القناة): الشاشة بتعرض رسالة واضحة بدل ما تقع.
class StickerSafChannel {
  const StickerSafChannel({MethodChannel channel = _defaultChannel})
      : _channel = channel;

  static const String channelName = 'rasayel/sticker_saf';
  static const MethodChannel _defaultChannel = MethodChannel(channelName);

  final MethodChannel _channel;

  /// بيفتح منتقي المجلد (ACTION_OPEN_DOCUMENT_TREE) على مجلد واتساب
  /// ويقرا الملفات. null = المستخدم قفل من غير اختيار.
  Future<SafFolderListing?> pickFolder() async {
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('pickWhatsAppFolder');
      if (raw is! Map) return null;
      final map = Map<Object?, Object?>.from(raw);
      if (map['cancelled'] == true) return null;
      return SafFolderListing.fromMap(map);
    } on MissingPluginException {
      return const SafFolderListing(
        treeUri: '',
        folderName: '',
        files: <SafStickerFile>[],
        message: 'قراءة مجلد واتساب مش متاحة على النسخة دي من التطبيق.',
      );
    } on PlatformException catch (error) {
      return SafFolderListing(
        treeUri: '',
        folderName: '',
        files: const <SafStickerFile>[],
        message: error.message ?? 'مش قادرين نقرا المجلد ده.',
      );
    }
  }

  /// بايتات ملف واحد. الحد الأعلى بيتفرض في الطبقة الأصلية كمان، عشان
  /// ملف ضخم ما يتقراش في الذاكرة كلها.
  Future<Uint8List?> readBytes(String uri) async {
    if (kIsWeb || uri.isEmpty) return null;
    try {
      return await _channel.invokeMethod<Uint8List>(
        'readStickerBytes',
        <String, Object?>{'uri': uri},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
