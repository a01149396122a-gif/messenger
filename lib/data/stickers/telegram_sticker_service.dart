/// استيراد حزمة ملصقات من تيليجرام باللينك.
///
/// التطبيق مش بيكلم تيليجرام على طول: التوكن سر، ومكانه الوحيد Edge
/// Function على السيرفر. الفلو:
///
///   لينك → اسم الحزمة → الدالة بترجّع الميتاداتا وروابط الملصقات →
///   تنزيل الـWebP → حفظ محلي في نفس قاعدة الحزم (RasayelStickerDb).
///
/// الشبكة كلها خلف [TelegramPackSource] عشان الواجهة والاختبارات
/// تشتغل من غير شبكة.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'sticker_repository.dart';
import 'telegram_pack_link.dart';

/// أكبر حجم لملصق واحد. تيليجرام بيسمح بملصقات ثابتة صغيرة، والسقف ده
/// حماية من رد غريب مش من الاستخدام العادي.
const int telegramMaxStickerBytes = 1024 * 1024;

/// أقصى عدد ملصقات بنستوردها من حزمة واحدة.
const int telegramMaxStickers = 120;

/// سبب فشل الاستيراد، بشكل يتحوّل لرسالة عربية في الواجهة.
enum TelegramImportFailure {
  /// النص مش لينك حزمة.
  badLink,

  /// الدالة مش منشورة أو توكن البوت مش متظبط.
  notAvailable,

  /// تيليجرام مش لاقي الحزمة (اسم غلط أو حزمة مقفولة).
  packNotFound,

  /// الحزمة متحركة (Lottie) ومش متوافقة مع واتساب.
  animated,

  /// الشبكة قطعت أو السيرفر رفض.
  network,

  /// مفيش ولا ملصق صالح اتحفظ.
  empty,
}

class TelegramImportException implements Exception {
  const TelegramImportException(this.failure, {this.detail});

  final TelegramImportFailure failure;
  final String? detail;

  @override
  String toString() => 'TelegramImportException(${failure.name}${detail == null ? '' : ': $detail'})';
}

/// حزمة جاهزة للاستيراد: ميتاداتا + روابط الـWebP.
@immutable
class TelegramPackPreview {
  const TelegramPackPreview({
    required this.setName,
    required this.title,
    required this.publisher,
    required this.isAnimated,
    required this.stickerUrls,
  });

  final String setName;
  final String title;
  final String publisher;
  final bool isAnimated;
  final List<String> stickerUrls;

  int get count => stickerUrls.length;
}

/// مصدر بيانات الحزمة. التنفيذ الحقيقي بيكلم الـEdge Function،
/// والاختبارات بتحط واحد مزيّف.
abstract class TelegramPackSource {
  Future<TelegramPackPreview> fetch(String setName);
}

/// بينزّل ملصق واحد ويرجّع بايتاته.
typedef TelegramDownloader = Future<Uint8List> Function(String url);

/// بيسلّم مسارات الـWebP للجسر اللي بيكتب على الجهاز.
typedef TelegramPackSaver = Future<ImportedStickerPack?> Function({
  required String authority,
  required String packId,
  required String name,
  required String publisher,
  required List<String> uris,
});

/// نتيجة محاولة استيراد، جاهزة للعرض.
class TelegramImportResult {
  const TelegramImportResult({required this.imported, this.added, this.failure, this.detail});

  final bool imported;
  final int? added;
  final TelegramImportFailure? failure;
  final String? detail;

  static const TelegramImportResult ok = TelegramImportResult(imported: true);
}

/// الفلو كامل، من غير أي واجهة: بينادي المصدر، بينزّل، وبيسلّم
/// المسارات للجسر اللي بيكتب على الجهاز.
class TelegramStickerImporter {
  TelegramStickerImporter({
    required this.source,
    TelegramPackSaver? save,
    TelegramDownloader? downloader,
    Future<Directory> Function()? tempDirectory,
  })  : _save = save ?? StickerRepository.instance.importWebpPack,
        _download = downloader ?? _httpDownload,
        _tempDirectory = tempDirectory ?? getTemporaryDirectory;

  final TelegramPackSource source;
  final TelegramPackSaver _save;
  final TelegramDownloader _download;
  final Future<Directory> Function() _tempDirectory;

  /// بينفّذ الاستيراد من نص المستخدم (لينك أو اسم حزمة).
  Future<TelegramImportResult> run(String input) async {
    final setName = parseTelegramPackLink(input);
    if (setName == null) {
      return const TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.badLink,
      );
    }

    final TelegramPackPreview preview;
    try {
      preview = await source.fetch(setName);
    } on TelegramImportException catch (error) {
      return TelegramImportResult(
        imported: false,
        failure: error.failure,
        detail: error.detail,
      );
    } catch (error) {
      return TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.network,
        detail: error.runtimeType.toString(),
      );
    }

    if (preview.isAnimated) {
      return const TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.animated,
      );
    }
    if (preview.stickerUrls.isEmpty) {
      return const TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.empty,
      );
    }

    final Directory dir;
    try {
      dir = await _tempDirectory();
    } catch (error) {
      return TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.network,
        detail: error.runtimeType.toString(),
      );
    }

    final List<String> savedUris = <String>[];
    final int limit = preview.count > telegramMaxStickers
        ? telegramMaxStickers
        : preview.count;
    for (int index = 0; index < limit; index++) {
      final Uint8List bytes;
      try {
        bytes = await _download(preview.stickerUrls[index]);
      } catch (_) {
        // ملصق واحد تالف مش بيوقّع الحزمة كلها.
        continue;
      }
      if (bytes.isEmpty || bytes.length > telegramMaxStickerBytes) continue;
      try {
        final file = File('${dir.path}/tg_${preview.setName}_$index.webp');
        await file.writeAsBytes(bytes, flush: true);
        savedUris.add(Uri.file(file.path).toString());
      } catch (_) {
        continue;
      }
    }

    if (savedUris.isEmpty) {
      return const TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.empty,
      );
    }

    final ImportedStickerPack? pack = await _save(
      authority: 'telegram',
      packId: preview.setName,
      name: preview.title,
      publisher: preview.publisher,
      uris: savedUris,
    );
    if (pack == null) {
      return const TelegramImportResult(
        imported: false,
        failure: TelegramImportFailure.empty,
      );
    }
    return TelegramImportResult(imported: true, added: pack.stickerCount);
  }

  static Future<Uint8List> _httpDownload(String url) async {
    final response = await http
        .get(Uri.parse(url))
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw TelegramImportException(
        TelegramImportFailure.network,
        detail: 'http ${response.statusCode}',
      );
    }
    return response.bodyBytes;
  }
}
