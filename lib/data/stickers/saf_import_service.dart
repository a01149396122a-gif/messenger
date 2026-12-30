import 'package:flutter/foundation.dart';

import '../sticker_import.dart';
import '../sticker_import_service.dart';
import '../wastickers.dart';
import '../wastickers_import_service.dart';
import 'saf_import.dart';
import 'saf_import_channel.dart';
import 'sticker_metadata.dart';
import 'whatsapp_sticker_metadata.dart';

/// استيراد حزمة من مجلد واتساب.
///
/// بيمشي على نفس مسار استيراد `.wastickers` بالظبط: بيبني [WastickersPack]
/// من الملفات اللي اتقرات، وبيكمّل في [WastickersImportService.runPack]
/// (تحقق، تحويل، رفع، تراجع). مفيش مسار موازي، فأي إصلاح في أي خطوة
/// بيوصل للاتنين.
class StickerSafImportService {
  StickerSafImportService({
    StickerSafChannel? channel,
    WastickersImportService? importer,
    StickerHashLedger? ledger,
  })  : _channel = channel ?? const StickerSafChannel(),
        _importer = importer ?? WastickersImportService(),
        _ledger = ledger ?? PrefsStickerHashLedger();

  final StickerSafChannel _channel;
  final WastickersImportService _importer;
  final StickerHashLedger _ledger;

  /// بيفتح منتقي المجلد ويرجّع الملفات. null = المستخدم قفل.
  Future<SafFolderListing?> pickFolder() => _channel.pickFolder();

  /// بيجمّع الملفات لحزم، بعد استبعاد اللي اتستورد قبل كده (بالـhash).
  ///
  /// بيانات الحزمة (المعرّف/الاسم/المؤلف/الإيموجي) بتتقرا من الـEXIF جوه
  /// ملف الـWebP نفسه — واتساب بيكتبها هناك. الملفات اللي مفيهاش EXIF
  /// (ملصقات مخصصة، أو ملفات اتجرّدت منه) مش مرفوضة: بتتحسب في حزمة باسم
  /// المجلد والمستخدم يسميها.
  Future<List<SafPackGroup>> groups(SafFolderListing listing) async {
    final known = await _ledger.knownHashes();
    final enriched = <SafStickerFile>[];
    for (final file in listing.files) {
      if (file.skipReason != null || file.isTray) {
        enriched.add(file);
        continue;
      }
      if (enriched.length >= safMaxMetadataReads) break;
      final bytes = await _channel.readBytes(file.uri);
      if (bytes == null || bytes.isEmpty) {
        enriched.add(file.copyWith(skipReason: 'الملف مش مقروء'));
        continue;
      }
      // محلّلين مستقلين لنفس البنية: الأول، ولو رجّع null بنجرّب التاني.
      // الحقول مش إجبارية — أي ملف مش مقروء بيتحسب في «ملصقات مبعثرة».
      final meta = readWhatsAppStickerMetadata(bytes);
      final fallback = meta == null ? readStickerPackInfo(bytes) : null;
      enriched.add(file.copyWith(
        packId: meta?.packId ?? fallback?.id,
        packName: meta?.packName ?? fallback?.name,
        publisher: meta?.publisher ?? fallback?.publisher,
        emojis: (meta?.emojis.isNotEmpty ?? false)
            ? meta!.emojis
            : (fallback?.emojis.isNotEmpty ?? false ? fallback!.emojis : null),
        contentHash: file.contentHash ?? stickerContentHash(bytes),
      ));
    }
    return groupSafFiles(
      enriched,
      folderName: listing.folderName,
      knownHashes: known,
    );
  }

  /// بيستورد حزمة واحدة: قراءة البايتات، تحقق بنفس حدود الباكت، وبعدين
  /// نفس مسار الرفع.
  Future<WastickersImportOutcome> importGroup({
    required String uid,
    required SafPackGroup group,
    String? nameOverride,
    ValueNotifier<StickerImportProgress>? progress,
    StickerImportCancel? cancel,
  }) async {
    if (group.stickers.isEmpty) {
      return const WastickersImportOutcome(
        error: 'مفيش ملصقات صالحة في الحزمة دي.',
      );
    }
    final tooMany = packSizeError(group.stickers.length);
    if (tooMany != null) return WastickersImportOutcome(error: tooMany);

    final stickers = <WastickersSticker>[];
    final hashes = <String>[];
    var index = 0;
    progress?.value = StickerImportProgress(total: group.stickers.length);

    for (final file in group.stickers) {
      if (cancel?.requested ?? false) {
        return const WastickersImportOutcome(cancelled: true);
      }
      final bytes = await _channel.readBytes(file.uri);
      if (bytes == null || bytes.isEmpty) {
        return WastickersImportOutcome(
          error: 'مش قادرين نقرا «${file.displayName}» من المجلد.',
        );
      }
      final check = validateSticker(bytes: bytes, size: bytes.length);
      if (!check.passed) {
        return WastickersImportOutcome(
          error: 'الملصق «${file.displayName}» مرفوض: ${check.reason!.arabic}',
        );
      }
      stickers.add(WastickersSticker(
        sourceName: file.displayName,
        bytes: bytes,
        emojis: file.emojis,
        needsConversion: false,
      ));
      hashes.add(file.contentHash ?? stickerContentHash(bytes));
      index++;
      progress?.value =
          progress.value.copyWith(done: index, current: file.displayName);
    }

    // الأيقونة: اللي في المجلد لو موجودة، وإلا أول ملصق بيتحول لـ٩٦×٩٦
    // (نفس تحويل مسار الحزم). الحزمة من غير أيقونة بترفض في الباكت.
    final trayFile = group.tray ?? group.stickers.first;
    final trayBytes = await _channel.readBytes(trayFile.uri);
    if (trayBytes == null || trayBytes.isEmpty) {
      return const WastickersImportOutcome(
        error: 'مش قادرين نقرا أيقونة الحزمة من المجلد.',
      );
    }
    final trayReady = validateStickerTray(bytes: trayBytes, size: trayBytes.length);

    final outcome = await _importer.runPack(
      pack: WastickersPack(
        identifier: group.id,
        name: nameOverride ?? group.name,
        publisher: group.publisher,
        trayName: trayFile.displayName,
        trayBytes: trayBytes,
        trayNeedsConversion: !trayReady,
        stickers: stickers,
      ),
      uid: uid,
      nameOverride: nameOverride,
      progress: progress,
      cancel: cancel,
    );
    if (outcome.addedSomething) await _ledger.remember(hashes);
    return outcome;
  }
}
