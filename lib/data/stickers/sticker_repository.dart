import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// ملصق واحد جوه حزمة مستوردة من تطبيق ملصقات تاني.
///
/// الملف محفوظ على الجهاز نفسه (WebP جوه مساحة التطبيق)، عشان الحزمة
/// تفضل شغالة بعد ما المستخدم يمسح تطبيق الملصقات، وبدون نت.
final class ImportedSticker {
  const ImportedSticker({
    required this.fileName,
    required this.absolutePath,
    required this.emojis,
    required this.isAnimated,
    required this.sortOrder,
  });

  final String fileName;
  final String absolutePath;
  final List<String> emojis;
  final bool isAnimated;
  final int sortOrder;

  factory ImportedSticker.fromMap(Map<Object?, Object?> m) => ImportedSticker(
        fileName: m['fileName'] as String? ?? '',
        absolutePath: m['absolutePath'] as String? ?? '',
        emojis: (m['emojis'] as List<Object?>?)
                ?.whereType<String>()
                .toList(growable: false) ??
            const <String>[],
        isAnimated: m['isAnimated'] as bool? ?? false,
        sortOrder: (m['sortOrder'] as num?)?.toInt() ?? 0,
      );
}

/// حزمة ملصقات مستوردة، زي ما هي محفوظة في قاعدة البيانات المحلية.
final class ImportedStickerPack {
  const ImportedStickerPack({
    required this.packKey,
    required this.sourceAuthority,
    required this.externalPackId,
    required this.name,
    required this.publisher,
    required this.trayIconPath,
    required this.imageDataVersion,
    required this.isAnimated,
    required this.stickerCount,
    required this.installedAtMs,
    this.stickers = const <ImportedSticker>[],
  });

  final String packKey;
  final String sourceAuthority;
  final String externalPackId;
  final String name;
  final String publisher;
  final String trayIconPath;
  final String imageDataVersion;
  final bool isAnimated;
  final int stickerCount;
  final int installedAtMs;
  final List<ImportedSticker> stickers;

  factory ImportedStickerPack.fromMap(Map<Object?, Object?> m) =>
      ImportedStickerPack(
        packKey: m['packKey'] as String? ?? '',
        sourceAuthority: m['sourceAuthority'] as String? ?? '',
        externalPackId: m['externalPackId'] as String? ?? '',
        name: m['name'] as String? ?? '',
        publisher: m['publisher'] as String? ?? '',
        trayIconPath: m['trayIconPath'] as String? ?? '',
        imageDataVersion: m['imageDataVersion'] as String? ?? '1',
        isAnimated: m['isAnimated'] as bool? ?? false,
        stickerCount: (m['stickerCount'] as num?)?.toInt() ?? 0,
        installedAtMs: (m['installedAtMs'] as num?)?.toInt() ?? 0,
        stickers: <ImportedSticker>[
          for (final item in (m['stickers'] as List<Object?>?) ?? const <Object?>[])
            if (item is Map) ImportedSticker.fromMap(Map<Object?, Object?>.from(item)),
        ],
      );
}

/// الجسر بين Dart والحزم المستوردة على أندرويد.
///
/// كل النداءات بترجع فاضية على الويب أو لو المنصة مش أندرويد: الشيت
/// بيفضل شغال بالحزم التانية بدل ما يقع.
class StickerRepository {
  StickerRepository._() {
    if (!kIsWeb) {
      // لو القناة اتركّبت قبل ما الـengine يجهز، الاستثناء ده كان هيطلع
      // من أول بناء للسينجلتون — يعني من أول فتح للشيت.
      try {
        _channel.setMethodCallHandler(_handleCallback);
      } catch (_) {
        // الشيت بيكمّل بالحزم التانية بدل ما يقع.
      }
    }
  }

  static final StickerRepository instance = StickerRepository._();

  static const String channelName = 'rasayel/stickers';
  static const MethodChannel _channel = MethodChannel(channelName);

  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// بيطلع لما المستخدم يضيف أو يحذف حزمة من بره الشيت (نافذة الإضافة).
  Stream<void> get onPacksChanged => _changes.stream;

  Future<void> _handleCallback(MethodCall call) async {
    if (call.method != 'onStickerPacksChanged') return;
    // الـcontroller بيقفل مع التطبيق؛ الإضافة على controller مقفول بترمي
    // في مسار الـplatform channel (استثناء غير ملتقط).
    try {
      _changes.add(null);
    } catch (_) {
      // متعمّد.
    }
  }

  /// كل الحزم المستوردة، الأحدث الأول.
  Future<List<ImportedStickerPack>> listPacks() async {
    if (kIsWeb) return const <ImportedStickerPack>[];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>('listStickerPacks');
      if (raw == null) return const <ImportedStickerPack>[];
      return <ImportedStickerPack>[
        for (final item in raw)
          if (item is Map) ImportedStickerPack.fromMap(Map<Object?, Object?>.from(item)),
      ];
    } on MissingPluginException {
      return const <ImportedStickerPack>[];
    } on PlatformException {
      return const <ImportedStickerPack>[];
    }
  }

  /// حزمة كاملة بملصقاتها.
  Future<ImportedStickerPack?> getPack(String packKey) async {
    if (kIsWeb || packKey.isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>(
        'getStickerPack',
        <String, Object?>{'packKey': packKey},
      );
      if (raw is! Map) return null;
      return ImportedStickerPack.fromMap(Map<Object?, Object?>.from(raw));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// استيراد حزمة من صور WebP جاهزة (تيليجرام) بمفتاح ثابت من
  /// (المصدر، معرّف الحزمة): إعادة الاستيراد بتحدّث نفس الحزمة.
  ///
  /// الشبكة والتنزيل بره؛ هنا الكتابة على الجهاز بس.
  Future<ImportedStickerPack?> importWebpPack({
    required String authority,
    required String packId,
    required String name,
    required String publisher,
    required List<String> uris,
  }) async {
    if (kIsWeb || packId.isEmpty || uris.isEmpty) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>(
        'importWebpPack',
        <String, Object?>{
          'authority': authority,
          'packId': packId,
          'name': name,
          'publisher': publisher,
          'uris': uris,
        },
      );
      if (raw is! Map) return null;
      return ImportedStickerPack.fromMap(Map<Object?, Object?>.from(raw));
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// حذف حزمة من الجهاز (الملفات وقاعدة البيانات).
  Future<bool> deletePack(String packKey) async {
    if (kIsWeb || packKey.isEmpty) return false;
    try {
      return await _channel.invokeMethod<bool>(
            'deleteStickerPack',
            <String, Object?>{'packKey': packKey},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
